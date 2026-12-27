// Backs up this repo to the Edge IT R2 bucket "edge-code-backups" (second copy; GitHub is the main copy).
//  - source snapshot (git archive of the commit) -> apps/<name>/<name>-<stamp>-v<version>-source.tar.gz
//  - release zips in dist/ (when present)         -> apps/<name>/<stamp>-v<version>/<zip name>
//  - info.json next to them, and CATALOG.json at the bucket root is updated.
// Needs CLOUDFLARE_API_TOKEN with Workers R2 Storage (write). Same bucket layout as the Edge IT website backups.
import { readFileSync, writeFileSync, readdirSync, mkdtempSync, existsSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
const run = promisify(execFile);

const cfg = JSON.parse(readFileSync("tools/backup.json", "utf8"));
const ACCT = cfg.account_id;
const BUCKET = "edge-code-backups";
const NAME = cfg.app.name;
if (!process.env.CLOUDFLARE_API_TOKEN) throw new Error("CLOUDFLARE_API_TOKEN is not set");
const WR = process.env.WRANGLER || "wrangler";
const env = { ...process.env, CLOUDFLARE_ACCOUNT_ID: ACCT };
const tmp = mkdtempSync(join(tmpdir(), "bk-"));

const version = (readFileSync(cfg.version_file, "utf8").match(new RegExp(cfg.version_regex)) ||
  [])[1];
if (!version) throw new Error(`version not found in ${cfg.version_file}`);
const parts = Object.fromEntries(
  new Intl.DateTimeFormat("en-CA", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
  })
    .formatToParts(new Date())
    .map((x) => [x.type, x.value]),
);
const stamp = `${parts.year}-${parts.month}-${parts.day}-${parts.hour}${parts.minute}`;
const sha = process.env.GITHUB_SHA || "HEAD";
const repo = process.env.GITHUB_REPOSITORY || cfg.repo;
const now = new Date().toISOString();
const note = `v${version} backed up from GitHub (${repo}@${sha.slice(0, 7)})`;

async function put(key, file, type) {
  for (let i = 1; i <= 3; i++) {
    try {
      await run(
        WR,
        [
          "r2",
          "object",
          "put",
          `${BUCKET}/${key}`,
          "--file",
          file,
          "--content-type",
          type,
          "--remote",
        ],
        { env, maxBuffer: 1 << 26 },
      );
      return;
    } catch (e) {
      if (i === 3) throw new Error(`upload failed for ${key}: ${e.stderr || e.message}`);
      await new Promise((r) => setTimeout(r, 2000 * i));
    }
  }
}
// Returns null only when the object is not there. Any other failure is retried, then stops the run.
async function get(key) {
  const f = join(tmp, "get-" + key.replace(/[^a-z0-9.]/gi, "_"));
  for (let i = 1; i <= 3; i++) {
    try {
      await run(WR, ["r2", "object", "get", `${BUCKET}/${key}`, "--file", f, "--remote"], { env });
      return readFileSync(f, "utf8");
    } catch (e) {
      if (/specified key does not exist/i.test(e.stderr)) return null;
      if (i === 3) throw new Error(`download failed for ${key}: ${e.stderr || e.message}`);
      await new Promise((r) => setTimeout(r, 2000 * i));
    }
  }
}

// 1. Source snapshot of exactly this commit
const srcFile = join(tmp, "source.tar.gz");
await run("git", ["archive", "--format=tar.gz", "-o", srcFile, sha]);
const srcKey = `apps/${NAME}/${NAME}-${stamp}-v${version}-source.tar.gz`;
await put(srcKey, srcFile, "application/gzip");
console.log(`backed up source -> ${srcKey}`);

// 2. Release zips from the Build run (only present on workflow_run backups)
const zips = existsSync("dist") ? readdirSync("dist").filter((f) => f.endsWith(".zip")) : [];
const folder = `apps/${NAME}/${stamp}-v${version}/`;
for (const z of zips) {
  await put(folder + z, join("dist", z), "application/zip");
  console.log(`backed up ${z} -> ${folder}${z}`);
}

// 3. info.json
const old = JSON.parse((await get(`apps/${NAME}/info.json`)) || "{}");
const info = {
  ...old,
  name: NAME,
  type: cfg.app.type,
  description: cfg.app.description,
  url: cfg.app.url,
  owner: old.owner || "Edge IT",
  github: `https://github.com/${repo}`,
  version,
  latest_backup: srcKey,
  latest_zips: zips.length ? folder : old.latest_zips,
  updated: now,
  last_change: note,
};
const fi = join(tmp, "info.json");
writeFileSync(fi, JSON.stringify(info, null, 2));
await put(`apps/${NAME}/info.json`, fi, "application/json");

// 4. CATALOG.json (read fresh right before writing, to keep other projects' updates)
const cat = JSON.parse((await get("CATALOG.json")) || "{}");
cat.apps ||= [];
cat.websites ||= [];
let entry = cat.apps.find((x) => x.name === NAME);
if (!entry) {
  entry = { folder: `apps/${NAME}/`, name: NAME, type: cfg.app.type, owner: "Edge IT" };
  cat.apps.push(entry);
}
Object.assign(entry, {
  description: cfg.app.description,
  url: cfg.app.url,
  github: `https://github.com/${repo}`,
  version,
  latest_backup: srcKey,
  updated: now,
  last_change: note,
});
cat.updated = now;
const fc = join(tmp, "CATALOG.json");
writeFileSync(fc, JSON.stringify(cat, null, 2));
await put("CATALOG.json", fc, "application/json");
console.log(`CATALOG.json updated (${note})`);
