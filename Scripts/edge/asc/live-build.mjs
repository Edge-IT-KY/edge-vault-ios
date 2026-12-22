// Edge IT Vault (iOS): prints the build number of the App Store version that is really live (READY_FOR_SALE),
// as one number on stdout (0 when none is live). Read-only. Used by the "Force update" workflow.
// Usage: node live-build.mjs <bundle id> [IOS|MAC_OS]
import { api, all } from './lib.mjs';

const [bundleId = 'com.edgeitky.vault', platform = 'IOS'] = process.argv.slice(2);
// The bundleId filter is a prefix match (com.edgeitky.vault also finds com.edgeitky.vault-safari): pick the exact one.
const apps = (await api('GET', `/apps?filter[bundleId]=${encodeURIComponent(bundleId)}&fields[apps]=name,bundleId`)).data
  .filter((a) => a.attributes.bundleId === bundleId);
if (!apps.length) { console.error(`No app record for ${bundleId}`); process.exit(1); }
const versions = await all(`/apps/${apps[0].id}/appStoreVersions?filter[platform]=${platform}&limit=50`);
const state = (v) => v.attributes.appVersionState || v.attributes.appStoreState;
const live = versions.filter((v) => ['READY_FOR_SALE', 'READY_FOR_DISTRIBUTION'].includes(state(v)));
let best = 0;
for (const v of live) {
  const build = (await api('GET', `/appStoreVersions/${v.id}/build`)).data;
  const n = Number(build?.attributes?.version || 0);
  if (n > best) best = n;
}
console.error(`live versions: ${live.map((v) => v.attributes.versionString).join(', ') || 'none'}; build ${best}`);
console.log(best);
