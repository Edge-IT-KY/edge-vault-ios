#!/usr/bin/env node
// Edge IT Vault (iOS): small App Store Connect API helper for the TestFlight workflow. No dependencies.
//
// Credentials come from the environment (GitHub secrets), never from files in the repo:
//   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (path to the AuthKey_XXXX.p8 written by the workflow)
//
// Commands:
//   node asc.mjs check                          -> prints the team's apps (proves the key works)
//   node asc.mjs ensure-bundle-ids <base id>    -> registers <base> and its extension ids if missing
//   node asc.mjs list-dev-certs > before.json   -> ids of the team's development certificates
//   node asc.mjs delete-new-dev-certs before.json
//        deletes development certificates that were not in before.json (Xcode makes one per CI run
//        for automatic signing; deleting it keeps the team under Apple's certificate limit)
//   node asc.mjs app-id <bundle id>             -> prints the App Store Connect app id, or nothing
//   node asc.mjs list-certs                     -> table of the team's certificates (type, name, expiry; no secrets)
//   node asc.mjs register-device <name> <udid>  -> registers an iPhone as a test device (Xcode automatic signing
//        needs at least one device on the team to make development profiles; the archive is signed for
//        development and re-signed for the App Store at export)
//   node asc.mjs revoke-dev-certs               -> revokes ALL development certificates (only with Jeff's yes; App Store
//        and TestFlight builds are not affected, but a Mac that signs debug builds with one of them must make a new one)
import crypto from 'node:crypto';
import fs from 'node:fs';

const API = 'https://api.appstoreconnect.apple.com/v1';
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH } = process.env;

function b64url(buf) {
  return Buffer.from(buf).toString('base64').replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
}

function token() {
  if (!ASC_KEY_ID || !ASC_ISSUER_ID || !ASC_KEY_PATH) throw new Error('ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH must be set');
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: 'ES256', kid: ASC_KEY_ID, typ: 'JWT' }));
  const body = b64url(JSON.stringify({ iss: ASC_ISSUER_ID, iat: now, exp: now + 15 * 60, aud: 'appstoreconnect-v1' }));
  const key = crypto.createPrivateKey(fs.readFileSync(ASC_KEY_PATH));
  const sig = crypto.sign('sha256', Buffer.from(`${header}.${body}`), { key, dsaEncoding: 'ieee-p1363' });
  return `${header}.${body}.${b64url(sig)}`;
}

async function api(method, path, body) {
  const res = await fetch(path.startsWith('http') ? path : API + path, {
    method,
    headers: { Authorization: `Bearer ${token()}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  if (!res.ok) throw new Error(`${method} ${path} -> ${res.status}: ${text.slice(0, 600)}`);
  return text ? JSON.parse(text) : {};
}

async function all(path) {
  let out = [], next = path;
  while (next) { const r = await api('GET', next); out = out.concat(r.data); next = r.links?.next; }
  return out;
}

const EXTENSIONS = [
  ['', 'Edge IT Vault'],
  ['.autofill', 'Edge IT Vault Autofill'],
  ['.find-login-action-extension', 'Edge IT Vault Action Extension'],
  ['.share-extension', 'Edge IT Vault Share Extension'],
  ['.notification', 'Edge IT Vault Notification Extension'],
];

const devTypes = new Set(['DEVELOPMENT', 'IOS_DEVELOPMENT']);

const [cmd, arg] = process.argv.slice(2);
switch (cmd) {
  case 'check': {
    const apps = await all('/apps?limit=200&fields[apps]=bundleId,name');
    console.log(`API key works. ${apps.length} app(s) in App Store Connect:`);
    for (const a of apps) console.log(`  ${a.attributes.name}  (${a.attributes.bundleId}, id ${a.id})`);
    break;
  }
  case 'ensure-bundle-ids': {
    if (!arg) throw new Error('usage: ensure-bundle-ids <base bundle id>');
    const have = new Set((await all('/bundleIds?limit=200&fields[bundleIds]=identifier')).map((b) => b.attributes.identifier));
    for (const [suffix, name] of EXTENSIONS) {
      const identifier = arg + suffix;
      if (have.has(identifier)) { console.log(`exists     ${identifier}`); continue; }
      await api('POST', '/bundleIds', { data: { type: 'bundleIds', attributes: { identifier, name, platform: 'IOS' } } });
      console.log(`registered ${identifier}`);
    }
    break;
  }
  case 'list-dev-certs': {
    const certs = await all('/certificates?limit=200&fields[certificates]=certificateType,name,serialNumber');
    console.log(JSON.stringify(certs.filter((c) => devTypes.has(c.attributes.certificateType)).map((c) => c.id)));
    break;
  }
  case 'delete-new-dev-certs': {
    const before = new Set(JSON.parse(fs.readFileSync(arg, 'utf8')));
    const certs = await all('/certificates?limit=200&fields[certificates]=certificateType,name,serialNumber');
    for (const c of certs) {
      if (!devTypes.has(c.attributes.certificateType) || before.has(c.id)) continue;
      await api('DELETE', `/certificates/${c.id}`);
      console.log(`deleted development certificate ${c.attributes.name} (${c.attributes.serialNumber}) made by this run`);
    }
    break;
  }
  case 'app-id': {
    const apps = await all(`/apps?filter[bundleId]=${encodeURIComponent(arg)}&fields[apps]=bundleId`);
    const app = apps.find((a) => a.attributes.bundleId === arg);
    if (app) console.log(app.id);
    break;
  }
  case 'list-certs': {
    const certs = await all('/certificates?limit=200&fields[certificates]=certificateType,name,displayName,expirationDate,platform');
    const counts = {};
    for (const c of certs) counts[c.attributes.certificateType] = (counts[c.attributes.certificateType] || 0) + 1;
    console.log(`${certs.length} certificate(s): ${Object.entries(counts).map(([t, n]) => `${t} ${n}`).join(', ')}`);
    for (const c of certs.sort((a, b) => a.attributes.certificateType.localeCompare(b.attributes.certificateType))) {
      const a = c.attributes;
      console.log(`  ${a.certificateType.padEnd(22)} ${String(a.expirationDate).slice(0, 10)}  ${a.displayName || a.name}  (id ${c.id})`);
    }
    break;
  }
  case 'register-device': {
    const [, name, udid] = process.argv.slice(2);
    if (!name || !udid) throw new Error('usage: register-device <name> <udid>');
    const have = await all('/devices?limit=200&fields[devices]=name,udid,status');
    const found = have.find((d) => d.attributes.udid.toLowerCase() === udid.toLowerCase());
    if (found) { console.log(`exists     ${found.attributes.name} (${found.attributes.status})`); break; }
    await api('POST', '/devices', { data: { type: 'devices', attributes: { name, udid, platform: 'IOS' } } });
    console.log(`registered device ${name}`);
    break;
  }
  case 'revoke-dev-certs': {
    const certs = await all('/certificates?limit=200&fields[certificates]=certificateType,name,serialNumber');
    for (const c of certs) {
      if (!devTypes.has(c.attributes.certificateType)) continue;
      await api('DELETE', `/certificates/${c.id}`);
      console.log(`revoked development certificate ${c.attributes.name} (id ${c.id})`);
    }
    break;
  }
  default:
    console.error('usage: asc.mjs check | ensure-bundle-ids <id> | list-dev-certs | delete-new-dev-certs <file> | app-id <id> | list-certs | register-device <name> <udid> | revoke-dev-certs');
    process.exit(2);
}
