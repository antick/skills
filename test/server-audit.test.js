import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import test from "node:test";

const script = new URL("../skills/server-audit/scripts/collect.sh", import.meta.url);
const source = readFileSync(script, "utf8");
const collect = (...sections) => spawnSync("sh", ["-s", "--", ...sections], {
  input: source, encoding: "utf8", timeout: 60_000,
});
const linux = { skip: process.platform !== "linux" && "the collector supports Linux only" };

test("collector runs over stdin and reports only the requested sections", linux, () => {
  const result = collect("system", "accounts");
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.stdout.match(/^== .+$/gm), ["== system", "== accounts", "== end"]);
});

test("collector marks root-only checks as unchecked instead of passing them", {
  skip: linux.skip || (process.getuid() === 0 && "requires a non-root user"),
}, () => {
  const { stdout } = collect("accounts");
  assert.match(stdout, /-- accounts with an empty password\n\[not checked: needs root\]/);
});

test("collector rejects unknown sections before collecting anything", linux, () => {
  const result = collect("system", "nonsense");
  assert.equal(result.status, 2);
  assert.match(result.stderr, /unknown section 'nonsense'/);
  assert.equal(result.stdout, "");
});

test("every documented section has an implementation", () => {
  const sections = source.match(/^ALL="(.+)"$/m)[1].split(" ");
  const implemented = [...source.matchAll(/^section_(\w+)\(\)/gm)].map((match) => match[1]);
  assert.deepEqual(implemented, sections);
});
