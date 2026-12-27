// Backs up this repo to the Edge IT R2 bucket "edge-code-backups" (second copy; GitHub is the main copy).
//  - source snapshot (git archive of the commit) -> apps/<name>/<name>-<stamp>-v<version>-source.tar.gz
//  - release zips in dist/ (when present)         -> apps/<name>/<stamp>-v<version>/<zip name>
//  - info.json next to them, and CATALOG.json at the bucket root is updated. Every project writes that one file,
//    so it is written only if unchanged since it was read (R2 S3 API), and re-read and retried if not.
// Needs CLOUDFLARE_API_TOKEN with Workers R2 Storage (write). Same bucket layout as the Edge IT website backups.
// Also needs the AWS CLI (preinstalled on GitHub runners); its S3 login is derived from the same token.
import { readFileSync, writeFileSync, readdirSync, mkdtempSync, existsSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { createHash } from "node:crypto";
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
const AWS = process.env.AWS_CLI || "aws";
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
// R2's S3 login for an API token: the token's id, and the SHA-256 of the token itself.
async function s3Env() {
  const token = process.env.CLOUDFLARE_API_TOKEN;
  // account-owned token, else user token
  for (const owner of [`accounts/${ACCT}`, "user"]) {
    const res = await fetch(`https://api.cloudflare.com/client/v4/${owner}/tokens/verify`, {
      headers: { authorization: `Bearer ${token}` },
    });
    const id = res.ok && (await res.json()).result?.id;
    if (id)
      return {
        ...process.env,
        AWS_ACCESS_KEY_ID: id,
        AWS_SECRET_ACCESS_KEY: createHash("sha256").update(token).digest("hex"),
        AWS_SESSION_TOKEN: "",
        AWS_DEFAULT_REGION: "auto",
        AWS_REQUEST_CHECKSUM_CALCULATION: "when_required",
        AWS_RESPONSE_CHECKSUM_VALIDATION: "when_required",
      };
  }
  throw new Error("could not get the token id for the R2 S3 login");
}
// Read, change and write a file that other projects also write. The upload only succeeds if nobody else
// wrote the file since this read; otherwise start again from their version.
async function updateShared(key, change) {
  const e2 = await s3Env();
  const f = join(tmp, "shared-" + key.replace(/[^a-z0-9.]/gi, "_"));
  const url = `https://${ACCT}.r2.cloudflarestorage.com`;
  const s3 = (op, ...args) =>
    run(
      AWS,
      [
        "s3api",
        op,
        "--endpoint-url",
        url,
        "--bucket",
        BUCKET,
        "--key",
        key,
        "--output",
        "json",
        ...args,
      ],
      { env: e2 },
    );
  for (let i = 1; ; i++) {
    let step = "download";
    try {
      let etag = null;
      try {
        etag = JSON.parse((await s3("get-object", f)).stdout).ETag;
      } catch (e) {
        if (!/NoSuchKey/.test(e.stderr)) throw e;
      }
      const data = etag ? JSON.parse(readFileSync(f, "utf8")) : {};
      change(data);
      writeFileSync(f, JSON.stringify(data, null, 2));
      step = "upload";
      const only = etag ? ["--if-match", etag] : ["--if-none-match", "*"];
      await s3("put-object", "--body", f, "--content-type", "application/json", ...only);
      return;
    } catch (e) {
      if (i === 8) throw new Error(`${step} failed for ${key}: ${e.stderr || e.message}`);
      // random, so two runs don't retry in step
      await new Promise((r) => setTimeout(r, Math.random() * 1000 * i));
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

// 4. CATALOG.json (shared with other projects).
await updateShared("CATALOG.json", (cat) => {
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
});
console.log(`CATALOG.json updated (${note})`);
