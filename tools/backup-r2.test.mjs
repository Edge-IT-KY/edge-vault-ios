// Run: node --test tools/backup-r2.test.mjs
// Runs backup-r2.mjs against a fake wrangler, so nothing real is read or written.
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

function backup(failKey) {
  const dir = mkdtempSync(join(tmpdir(), "bktest-"));
  for (const d of ["tools", "bucket"]) mkdirSync(join(dir, d));
  writeFileSync(join(dir, "r2"), FAKE_R2);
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
  writeFileSync(join(dir, "bucket/CATALOG.json"), JSON.stringify(OTHER));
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
    FAIL_KEY: failKey || "",
  };
  delete env.GITHUB_SHA;
  delete env.GITHUB_REPOSITORY;
  const r = spawnSync(process.execPath, [SCRIPT], { cwd: dir, encoding: "utf8", env });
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
