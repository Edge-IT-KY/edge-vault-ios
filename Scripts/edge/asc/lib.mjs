// Edge IT Vault (iOS): shared App Store Connect API helpers (JWT from the API key, JSON requests, paging).
// Credentials come from the environment (GitHub secrets), never from files in the repo:
//   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (path to the AuthKey_XXXX.p8 written by the workflow)
import crypto from 'node:crypto';
import fs from 'node:fs';

export const API = 'https://api.appstoreconnect.apple.com/v1';
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH } = process.env;

export function b64url(buf) {
  return Buffer.from(buf).toString('base64').replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
}

export function token() {
  if (!ASC_KEY_ID || !ASC_ISSUER_ID || !ASC_KEY_PATH) throw new Error('ASC_KEY_ID, ASC_ISSUER_ID and ASC_KEY_PATH must be set');
  const now = Math.floor(Date.now() / 1000);
  const header = b64url(JSON.stringify({ alg: 'ES256', kid: ASC_KEY_ID, typ: 'JWT' }));
  const body = b64url(JSON.stringify({ iss: ASC_ISSUER_ID, iat: now, exp: now + 15 * 60, aud: 'appstoreconnect-v1' }));
  const key = crypto.createPrivateKey(fs.readFileSync(ASC_KEY_PATH));
  const sig = crypto.sign('sha256', Buffer.from(`${header}.${body}`), { key, dsaEncoding: 'ieee-p1363' });
  return `${header}.${body}.${b64url(sig)}`;
}

// Every error Apple returned, one per line, including the nested "associatedErrors" that hold the real reason
// (for example what is missing on a version that cannot be reviewed). Falls back to the raw text if it isn't JSON.
export function describeErrors(text) {
  let errors;
  try { errors = JSON.parse(text).errors; } catch { /* not JSON */ }
  if (!Array.isArray(errors) || !errors.length) return text.slice(0, 4000);
  const lines = [];
  const add = (e, indent, where) => {
    const source = e.source?.pointer || e.source?.parameter;
    lines.push(`${indent}${where ? `${where}: ` : ''}${e.code}: ${e.title || ''} ${e.detail || ''}${source ? ` (${source})` : ''}`);
    for (const [resource, list] of Object.entries(e.meta?.associatedErrors || {})) {
      for (const inner of list) add(inner, `${indent}  `, resource);
    }
  };
  for (const e of errors) add(e, '  ', '');
  return `\n${lines.join('\n')}`;
}

export async function api(method, path, body) {
  const res = await fetch(path.startsWith('http') ? path : API + path, {
    method,
    headers: { Authorization: `Bearer ${token()}`, 'Content-Type': 'application/json' },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  if (!res.ok) {
    const error = new Error(`${method} ${path} -> ${res.status}: ${describeErrors(text)}`);
    error.status = res.status;
    throw error;
  }
  return text ? JSON.parse(text) : {};
}

export async function all(path) {
  let out = [], next = path;
  while (next) { const r = await api('GET', next); out = out.concat(r.data); next = r.links?.next; }
  return out;
}
