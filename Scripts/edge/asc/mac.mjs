#!/usr/bin/env node
// Edge IT Vault for Safari (Mac App Store): App Store Connect API helper for .github/workflows/edge-safari-mac.yml.
// The Safari app is built from Edge-IT-KY/edge-vault-extension (apps/browser/src/safari) and signed here because this
// repo already holds the App Store Connect API key secrets. No dependencies.
//
// Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (see lib.mjs).
// Commands:
//   node mac.mjs ensure-bundle-ids <app id>         registers <app id> and <app id>.extension for macOS if missing
//   node mac.mjs app-id <bundle id>                 prints the App Store Connect app id, or nothing
//   node mac.mjs uploaded <bundle id> <version>     prints "yes" if a build of that version is already in App Store Connect
//   node mac.mjs cert <type> <key.pem> <csr> <out.cer>
//        writes the MAC_APP_DISTRIBUTION or MAC_INSTALLER_DISTRIBUTION certificate that belongs to the stored signing
//        key and prints its id. A certificate the team already has for that key is reused; only when there is none
//        (first run, or it is about to expire) is one created from <csr>. If Apple refuses (the team is at its limit
//        for that type) it fails. It never revokes a certificate: a person decides that.
//   node mac.mjs make-profiles <app id> <cert id> <dir>
//        Mac App Store profiles for the app and its extension: <dir>/<UUID>.provisionprofile, profiles.json, profile-ids.json
//   node mac.mjs cleanup <profile-ids.json>         deletes this run's profiles. The certificates are KEPT: Apple
//        checks the installer certificate of a .pkg when it is submitted for review, and rejects the build
//        (ITMS-90721 Certificate Revoked) if it was revoked after the upload.
import crypto from 'node:crypto';
import fs from 'node:fs';
import { api, all } from './lib.mjs';

export const TARGETS = [
  ['', 'Edge IT Vault for Safari'],
  ['.extension', 'Edge IT Vault Safari Extension'],
];
const CERT_TYPES = new Set(['MAC_APP_DISTRIBUTION', 'MAC_INSTALLER_DISTRIBUTION']);
// A certificate this close to expiring is not reused.
const EXPIRY_MARGIN_MS = 7 * 24 * 60 * 60 * 1000;

const spki = (publicKey) => publicKey.export({ type: 'spki', format: 'der' }).toString('base64');

// The newest still-valid certificate of this type whose public key belongs to our private key, or undefined.
async function certFor(type, keyPath) {
  const ours = spki(crypto.createPublicKey(fs.readFileSync(keyPath)));
  const certs = await all(`/certificates?filter[certificateType]=${type}&limit=200`);
  const usable = certs.filter(({ attributes: a }) => a.certificateType === type && a.certificateContent &&
    Date.parse(a.expirationDate) - Date.now() > EXPIRY_MARGIN_MS &&
    spki(new crypto.X509Certificate(Buffer.from(a.certificateContent, 'base64')).publicKey) === ours);
  return usable.sort((a, b) => Date.parse(b.attributes.expirationDate) - Date.parse(a.attributes.expirationDate))[0];
}

async function createCert(type, csrPath) {
  const csrContent = fs.readFileSync(csrPath, 'utf8').replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  const body = { data: { type: 'certificates', attributes: { certificateType: type, csrContent } } };
  try {
    return (await api('POST', '/certificates', body)).data;
  } catch (e) {
    if (e.status === 409) {
      console.error(`::error::Apple will not issue another ${type} certificate, and none of the existing ones ` +
        'belongs to the stored signing key. Nothing was revoked. Run the "Apple certificates" workflow to list them; ' +
        'revoking one needs Jeff\'s OK (Docs/EDGE-APP-STORE.md).');
    }
    throw e;
  }
}


async function appId(bundleId) {
  const apps = await all(`/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=bundleId`);
  return apps.find((a) => a.attributes.bundleId === bundleId)?.id;
}

const [cmd, ...args] = process.argv.slice(2);
if (cmd) {
  switch (cmd) {
    case 'ensure-bundle-ids': {
      const [base] = args;
      const have = new Map((await all('/bundleIds?limit=200&fields[bundleIds]=identifier,platform')).map((b) => [b.attributes.identifier, b.attributes.platform]));
      for (const [suffix, name] of TARGETS) {
        const identifier = base + suffix;
        if (have.has(identifier)) { console.log(`exists     ${identifier} (${have.get(identifier)})`); continue; }
        await api('POST', '/bundleIds', { data: { type: 'bundleIds', attributes: { identifier, name, platform: 'MAC_OS' } } });
        console.log(`registered ${identifier} (MAC_OS)`);
      }
      break;
    }
    case 'app-id': {
      const id = await appId(args[0]);
      if (id) console.log(id);
      break;
    }
    case 'uploaded': {
      const [bundleId, version] = args;
      const id = await appId(bundleId);
      if (!id) break;
      const versions = await all(`/preReleaseVersions?filter[app]=${id}&filter[platform]=MAC_OS&limit=200&fields[preReleaseVersions]=version`);
      if (versions.some((v) => v.attributes.version === version)) console.log('yes');
      break;
    }
    case 'cert': {
      const [type, keyPath, csrPath, outPath] = args;
      if (!CERT_TYPES.has(type)) throw new Error(`certificate type must be one of ${[...CERT_TYPES].join(', ')}`);
      let cert = await certFor(type, keyPath);
      if (cert) console.error(`reusing ${type} certificate ${cert.id}, valid until ${cert.attributes.expirationDate}`);
      else {
        cert = await createCert(type, csrPath);
        console.error(`created ${type} certificate ${cert.id}`);
      }
      fs.writeFileSync(outPath, Buffer.from(cert.attributes.certificateContent, 'base64'));
      console.log(cert.id);
      break;
    }
    case 'make-profiles': {
      const [base, certId, dir] = args;
      const ids = await all('/bundleIds?limit=200&fields[bundleIds]=identifier');
      const map = {}, made = [];
      const stamp = new Date().toISOString().replace(/[-:T]/g, '').slice(0, 12);
      for (const [suffix] of TARGETS) {
        const identifier = base + suffix;
        const b = ids.find((x) => x.attributes.identifier === identifier);
        if (!b) throw new Error(`bundle id ${identifier} is not registered`);
        const r = await api('POST', '/profiles', { data: { type: 'profiles',
          attributes: { name: `Edge IT Vault Safari CI ${identifier} ${stamp}`, profileType: 'MAC_APP_STORE' },
          relationships: { bundleId: { data: { type: 'bundleIds', id: b.id } }, certificates: { data: [{ type: 'certificates', id: certId }] } } } });
        const uuid = r.data.attributes.uuid;
        fs.writeFileSync(`${dir}/${uuid}.provisionprofile`, Buffer.from(r.data.attributes.profileContent, 'base64'));
        map[identifier] = uuid; made.push(r.data.id);
        console.error(`profile for ${identifier}: ${uuid}`);
      }
      fs.writeFileSync(`${dir}/profiles.json`, JSON.stringify(map));
      fs.writeFileSync(`${dir}/profile-ids.json`, JSON.stringify(made));
      break;
    }
    case 'cleanup': {
      const [idsPath] = args;
      if (idsPath && fs.existsSync(idsPath)) {
        for (const id of JSON.parse(fs.readFileSync(idsPath, 'utf8'))) {
          try { await api('DELETE', `/profiles/${id}`); console.log(`deleted profile ${id}`); } catch (e) { console.log(String(e)); }
        }
      }
      break;
    }
    default:
      console.error('usage: mac.mjs ensure-bundle-ids <id> | app-id <id> | uploaded <id> <version> | cert <type> <key> <csr> <out> | make-profiles <id> <cert> <dir> | cleanup <ids.json>');
      process.exit(2);
  }
}
