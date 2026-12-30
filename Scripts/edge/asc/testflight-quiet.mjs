// Turns off "automatically notify testers" for a build just uploaded to TestFlight, while Apple is still processing it,
// so testers are not emailed for every build (Jeff, 2026-12-30). Usage: node Scripts/edge/asc/testflight-quiet.mjs <bundle id> <build number>
import { createSign } from 'node:crypto';

const { KEY_ID: kid, ISSUER_ID: iss, KEY_P8: raw = '' } = process.env;
// The key secret may be the .p8 text or that text in base64.
const p8 = raw.includes('BEGIN') ? raw : Buffer.from(raw, 'base64').toString();
const [bundle, build] = process.argv.slice(2);
const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
function token() {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${b64({ alg: 'ES256', kid, typ: 'JWT' })}.${b64({ iss, iat: now, exp: now + 1200, aud: 'appstoreconnect-v1' })}`;
  return `${unsigned}.${createSign('SHA256').update(unsigned).sign({ key: p8, dsaEncoding: 'ieee-p1363' }).toString('base64url')}`;
}
async function api(path, method = 'GET', data) {
  const r = await fetch('https://api.appstoreconnect.apple.com' + path, {
    method,
    headers: { authorization: 'Bearer ' + token(), 'content-type': 'application/json' },
    body: data ? JSON.stringify({ data }) : undefined,
  });
  if (!r.ok) throw new Error(`${method} ${path.split('?')[0]} -> ${r.status}`);
  return r.status === 204 ? {} : r.json();
}

const app = (await api(`/v1/apps?filter[bundleId]=${bundle}`)).data.find((a) => a.attributes.bundleId === bundle);
if (!app) throw new Error(`no app for ${bundle}`);
const until = Date.now() + 10 * 60e3;
for (;;) {
  const found = (await api(`/v1/builds?filter[app]=${app.id}&filter[version]=${build}&limit=1`)).data[0];
  if (found) {
    const detail = (await api(`/v1/builds/${found.id}/buildBetaDetail`)).data;
    await api(`/v1/buildBetaDetails/${detail.id}`, 'PATCH', { type: 'buildBetaDetails', id: detail.id, attributes: { autoNotifyEnabled: false } });
    console.log(`${bundle} build ${build}: tester notification off (was ${detail.attributes.autoNotifyEnabled}, build ${found.attributes.processingState})`);
    break;
  }
  if (Date.now() > until) throw new Error(`${bundle} build ${build} did not appear in App Store Connect`);
  await new Promise((r) => setTimeout(r, 10e3));
}
