// Tests for `mac.mjs cert` against a fake App Store Connect API (no network, no Apple account):
//   node --test Scripts/edge/asc/mac.test.mjs
// Needs openssl to make throwaway certificates.
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { test } from 'node:test';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'mac-cert-'));
const file = (name) => path.join(dir, name);
const openssl = (...args) => execFileSync('openssl', args, { stdio: 'pipe' });
const pem = { type: 'pkcs8', format: 'pem' };

fs.writeFileSync(file('asc.p8'), crypto.generateKeyPairSync('ec', { namedCurve: 'P-256' }).privateKey.export(pem));
for (const n of ['ours', 'other']) {
  fs.writeFileSync(file(`${n}.key`), crypto.generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey.export(pem));
  openssl('req', '-x509', '-key', file(`${n}.key`), '-subj', `/CN=${n}`, '-days', '30', '-outform', 'DER', '-out', file(`${n}.cer`));
}
openssl('req', '-new', '-key', file('ours.key'), '-subj', '/CN=test', '-out', file('ours.csr'));

const cert = (id, key, days = 30, type = 'MAC_APP_DISTRIBUTION') => ({ id, type: 'certificates', attributes: {
  certificateType: type, certificateContent: fs.readFileSync(file(`${key}.cer`)).toString('base64'),
  expirationDate: new Date(Date.now() + days * 86400000).toISOString() } });

// Replaces fetch in the child process: serves `list`, answers POST with `post`, and records every request.
fs.writeFileSync(file('fake.mjs'), `
import fs from 'node:fs';
const fake = JSON.parse(fs.readFileSync(process.env.FAKE, 'utf8'));
globalThis.fetch = async (url, init) => {
  fs.appendFileSync(process.env.FAKE + '.log', init.method + '\\n');
  if (init.method === 'GET') return new Response(JSON.stringify({ data: fake.list }));
  if (init.method === 'POST') return new Response(JSON.stringify(fake.post.body), { status: fake.post.status });
  throw new Error('unexpected ' + init.method);
};`);

function run(list, post = { status: 201, body: { data: cert('NEW', 'ours') } }) {
  fs.writeFileSync(file('fake.json'), JSON.stringify({ list, post }));
  fs.rmSync(file('fake.json.log'), { force: true });
  fs.rmSync(file('out.cer'), { force: true });
  const r = spawnSync(process.execPath, ['--import', pathToFileURL(file('fake.mjs')).href, path.join(here, 'mac.mjs'),
    'cert', 'MAC_APP_DISTRIBUTION', file('ours.key'), file('ours.csr'), file('out.cer')], { encoding: 'utf8',
    env: { ...process.env, FAKE: file('fake.json'), ASC_KEY_ID: 'K', ASC_ISSUER_ID: 'I', ASC_KEY_PATH: file('asc.p8') } });
  return { ...r, id: r.stdout.trim(), calls: fs.readFileSync(file('fake.json.log'), 'utf8').trim().split('\n') };
}

test('reuses the certificate that belongs to the stored key', () => {
  const r = run([cert('THEIRS', 'other'), cert('OLDER', 'ours', 20), cert('MINE', 'ours', 30)]);
  assert.equal(r.status, 0, r.stderr);
  assert.equal(r.id, 'MINE');
  assert.deepEqual(r.calls, ['GET']);
  assert.deepEqual(fs.readFileSync(file('out.cer')), fs.readFileSync(file('ours.cer')));
});

test('creates one only when none can be reused (other key, expiring, other type)', () => {
  const r = run([cert('THEIRS', 'other'), cert('EXPIRING', 'ours', 3), cert('INSTALLER', 'ours', 30, 'MAC_INSTALLER_DISTRIBUTION')]);
  assert.equal(r.status, 0, r.stderr);
  assert.equal(r.id, 'NEW');
  assert.deepEqual(r.calls, ['GET', 'POST']);
});

test('at the team limit it fails and revokes nothing', () => {
  const r = run([cert('THEIRS', 'other')], { status: 409, body: { errors: [{ code: 'ENTITY_ERROR', title: 'limit' }] } });
  assert.notEqual(r.status, 0);
  assert.match(r.stderr, /Nothing was revoked/);
  assert.deepEqual(r.calls, ['GET', 'POST']);
});
