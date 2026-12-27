// Run: node --test tools/backup-r2.test.mjs
// Runs backup-r2.mjs against a fake wrangler, a fake AWS CLI and a fake token check, so nothing real is read or written.
import test from "node:test";
import assert from "node:assert";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { spawnSync, execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const SCRIPT = fileURLToPath(new URL("./backup-r2.mjs", import.meta.url));
const OTHER = { apps: [{ name: "another-app" }], websites: [{ name: "another-site" }] };

// The script calls `$WRANGLER r2 object get|put <bucket/key> --file <f>`. With WRANGLER=node, node runs the file "r2" in the working folder.
const FAKE_R2 = `
const fs = require("node:fs");
const [, op, path, , file] = process.argv.slice(2);
const key = path.slice(path.indexOf("/") + 1);
const stored = "bucket/" + key.replace(/\\//g, "_");
if (op === "put") fs.copyFileSync(file, stored);
else if (key === process.env.FAIL_KEY) { console.error("503: Service Unavailable"); process.exit(1); }
else if (!fs.existsSync(stored)) { console.error("The specified key does not exist."); process.exit(1); }
else fs.copyFileSync(stored, file);
`;

// `$AWS_CLI s3api get-object|put-object ...`, with the same trick: node runs the file "s3api". The ETag is a hash of the content.
// RACE=1: another project writes the catalog just before this run's first upload.
const FAKE_S3 = `
const fs = require("node:fs");
const [, op, ...a] = process.argv.slice(1);
const opt = (n) => (a.includes(n) ? a[a.indexOf(n) + 1] : null);
const stored = "bucket/" + opt("--key");
const etag = () => require("node:crypto").createHash("md5").update(fs.readFileSync(stored)).digest("hex");
const fail = (m) => { console.error("An error occurred (" + m + ")"); process.exit(254); };
if (process.env.AWS_ACCESS_KEY_ID !== "token-id") fail("SignatureDoesNotMatch");
if (op === "get-object") {
  if (opt("--key") === process.env.FAIL_KEY) fail("InternalError");
  if (!fs.existsSync(stored)) fail("NoSuchKey");
  fs.copyFileSync(stored, a[a.length - 1]);
  console.log(JSON.stringify({ ETag: etag() }));
} else {
  if (process.env.RACE && !fs.existsSync("raced")) {
    const c = JSON.parse(fs.readFileSync(stored, "utf8"));
    c.apps.push({ name: "racing-app" });
    fs.writeFileSync(stored, JSON.stringify(c));
    fs.writeFileSync("raced", "");
  }
  const match = opt("--if-match");
  if (!match && opt("--if-none-match") !== "*") fail("unconditional write");
  if (match ? !fs.existsSync(stored) || etag() !== match : fs.existsSync(stored)) fail("PreconditionFailed");
  fs.copyFileSync(opt("--body"), stored);
}
`;

function backup(failKey, { race = "", catalog = OTHER } = {}) {
  const dir = mkdtempSync(join(tmpdir(), "bktest-"));
  for (const d of ["tools", "bucket"]) mkdirSync(join(dir, d));
  writeFileSync(join(dir, "r2"), FAKE_R2);
  writeFileSync(join(dir, "s3api"), FAKE_S3);
  writeFileSync(join(dir, "version.txt"), "version=1.2.3");
  const app = { name: "a", type: "t", description: "d", url: "u" };
  writeFileSync(
    join(dir, "tools/backup.json"),
    JSON.stringify({
      account_id: "x",
      repo: "o/a",
      version_file: "version.txt",
      version_regex: "version=([0-9.]+)",
      app,
    }),
  );
  if (catalog) writeFileSync(join(dir, "bucket/CATALOG.json"), JSON.stringify(catalog));
  const git = (...a) =>
    execFileSync(
      "git",
      ["-c", "user.name=t", "-c", "user.email=t", "-c", "commit.gpgsign=false", ...a],
      { cwd: dir },
    );
  git("init", "-q");
  git("add", "version.txt");
  git("commit", "-qm", "t");
  const env = {
    ...process.env,
    CLOUDFLARE_API_TOKEN: "fake",
    WRANGLER: process.execPath,
    AWS_CLI: process.execPath,
    FAIL_KEY: failKey || "",
    RACE: race,
  };
  delete env.GITHUB_SHA;
  delete env.GITHUB_REPOSITORY;
  const fakeApi =
    "data:text/javascript,globalThis.fetch=async()=>new Response(JSON.stringify({result:{id:'token-id'}}))";
  const r = spawnSync(process.execPath, ["--import", fakeApi, SCRIPT], {
    cwd: dir,
    encoding: "utf8",
    env,
  });
  const read = (k) =>
    existsSync(join(dir, "bucket", k))
      ? JSON.parse(readFileSync(join(dir, "bucket", k), "utf8"))
      : null;
  return { ...r, catalog: read("CATALOG.json"), info: read("apps_a_info.json") };
}

test("adds this repo to the catalog; a missing info.json is fine", () => {
  const r = backup();
  assert.strictEqual(r.status, 0, r.stderr);
  assert.deepStrictEqual(
    r.catalog.apps.map((a) => a.name),
    ["another-app", "a"],
  );
  assert.deepStrictEqual(r.catalog.websites, OTHER.websites);
});

test("a failed CATALOG.json download stops the run before the catalog is written", () => {
  const r = backup("CATALOG.json");
  assert.notStrictEqual(r.status, 0);
  assert.match(r.stderr, /download failed for CATALOG\.json/);
  assert.deepStrictEqual(r.catalog, OTHER);
});

test("a failed info.json download stops the run before it is written", () => {
  const r = backup("apps/a/info.json");
  assert.notStrictEqual(r.status, 0);
  assert.match(r.stderr, /download failed for apps\/a\/info\.json/);
  assert.strictEqual(r.info, null);
});

test("another project writing the catalog at the same moment loses nothing", () => {
  const r = backup("", { race: "1" });
  assert.strictEqual(r.status, 0, r.stderr);
  assert.deepStrictEqual(
    r.catalog.apps.map((a) => a.name),
    ["another-app", "racing-app", "a"],
  );
});

test("a missing catalog is created", () => {
  const r = backup("", { catalog: null });
  assert.strictEqual(r.status, 0, r.stderr);
  assert.deepStrictEqual(
    r.catalog.apps.map((a) => a.name),
    ["a"],
  );
});
