import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, utimesSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";

const script = new URL("../skills/server-audit/scripts/collect.sh", import.meta.url);
const source = readFileSync(script, "utf8");
const documentedSections = [
  "system", "ssh", "accounts", "firewall", "ports", "containers", "updates", "bans",
  "logins", "services", "resources", "files", "kernel", "jobs", "certs",
];
const linux = { skip: process.platform !== "linux" && "the collector supports Linux only" };

function collect(sections, env = {}) {
  return spawnSync("sh", ["-s", "--", ...sections], {
    input: source, encoding: "utf8", timeout: 120_000, env: { ...process.env, ...env },
  });
}

// A fake server: stub commands come first on PATH, and mounts, logs, and package
// databases are read from a temporary folder instead of the real system.
function fakeServer(context, stubs) {
  const root = mkdtempSync(path.join(os.tmpdir(), "server-audit-"));
  context.after(() => rmSync(root, { recursive: true, force: true }));
  const bin = path.join(root, "bin");
  const write = (name, content, mode = 0o644) => {
    const file = path.join(root, name);
    mkdirSync(path.dirname(file), { recursive: true });
    writeFileSync(file, content);
    chmodSync(file, mode);
    return file;
  };
  for (const [name, body] of Object.entries({ id: "echo 0", ...stubs })) {
    write(`bin/${name}`, `#!/bin/sh\n${body}\n`, 0o755);
  }
  const run = (...sections) => {
    const result = collect(sections, { PATH: `${bin}:${process.env.PATH}`, SERVER_AUDIT_ROOT: root });
    assert.equal(result.status, 0, result.stderr);
    return result.stdout;
  };
  return { root, write, run };
}

test("collector runs every documented section by default", linux, () => {
  const result = collect([]);
  assert.equal(result.status, 0, result.stderr);
  const blocks = result.stdout.split(/^== /m).slice(1);
  assert.deepEqual(blocks.map((block) => block.split("\n")[0]), [...documentedSections, "end"]);
  for (const block of blocks.slice(0, -1)) assert.match(block, /^-- .+\n./m, `no evidence: ${block}`);
});

test("collector reports only the requested sections", linux, () => {
  const result = collect(["system", "accounts"]);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.stdout.match(/^== .+$/gm), ["== system", "== accounts", "== end"]);
});

test("collector marks root-only checks as unchecked instead of passing them", linux, (context) => {
  const output = fakeServer(context, { id: "echo 1000" }).run("accounts", "logins");
  assert.match(output, /-- accounts with an empty password\n\[not checked: needs root\]/);
  assert.match(output, /-- ssh logins\n\[not checked: needs root\]/);
});

test("collector rejects unknown sections before collecting anything", linux, () => {
  const result = collect(["system", "nonsense"]);
  assert.equal(result.status, 2);
  assert.match(result.stderr, /unknown section 'nonsense'/);
  assert.equal(result.stdout, "");
});

for (const kernel of ["Darwin", "MINGW64_NT-10.0"]) {
  test(`collector stops on ${kernel} without collecting anything`, {
    skip: process.platform === "win32" && "requires a POSIX shell",
  }, (context) => {
    const { root } = fakeServer(context, { uname: `echo ${kernel}` });
    const result = collect([], { PATH: `${path.join(root, "bin")}:${process.env.PATH}` });
    assert.equal(result.status, 1);
    assert.match(result.stderr, /supports Linux only/);
    assert.equal(result.stdout, "");
  });
}

test("key check covers nologin accounts and custom key locations", linux, (context) => {
  const server = fakeServer(context, {
    sshd: 'printf "authorizedkeysfile .ssh/authorized_keys $SERVER_AUDIT_ROOT/keys/%%u $SERVER_AUDIT_ROOT/shared\\n"; echo "authorizedkeyscommand /usr/bin/lookup"',
  });
  const home = (user) => path.join(server.root, "home", user);
  server.write("etc/passwd", [
    `www-data:x:33:33::${home("www-data")}:/usr/sbin/nologin`,
    `bob:x:1000:1000::${home("bob")}:/bin/bash`,
    `nokeys:x:1001:1001::${home("nokeys")}:/bin/bash`,
  ].join("\n") + "\n");
  server.write("home/www-data/.ssh/authorized_keys", "# comment\nssh-ed25519 AAAA private-comment\n");
  server.write("keys/bob", "ssh-ed25519 AAAA\nssh-ed25519 BBBB\n");
  server.write("shared", "ssh-ed25519 CCCC\n");
  const output = server.run("ssh");
  assert.match(output, /www-data keys=1 shell=\/usr\/sbin\/nologin .*\.ssh\/authorized_keys\n/);
  assert.match(output, /bob keys=2 shell=\/bin\/bash .*\/keys\/bob\n/);
  assert.equal(output.match(/^\(every account\) keys=1 /gm).length, 1);
  assert.doesNotMatch(output, /nokeys keys|private-comment/);
  assert.match(output, /\[not checked: keys from AuthorizedKeysCommand\]/);
});

test("sudo rules include direct users, !authenticate, and included files", linux, (context) => {
  const server = fakeServer(context, {});
  server.write("etc/sudoers", [
    "# old ALL=(ALL) ALL",
    "root ALL=(ALL:ALL) ALL",
    "#1005 ALL=(ALL) ALL",
    `@includedir ${server.root}/etc/sudoers.d`,
    "#include extra-rules",
  ].join("\n") + "\n");
  server.write("etc/sudoers.d/deploy", "deploy ALL=(ALL) NOPASSWD: ALL\n");
  server.write("etc/sudoers.d/carol", "Defaults:carol !authenticate\ncarol ALL=(ALL) ALL\n");
  server.write("etc/sudoers.d/ignored.bak", "ghost ALL=(ALL) ALL\n");
  server.write("etc/extra-rules", "dave ALL=(ALL) ALL\n");
  const output = server.run("accounts");
  for (const rule of [
    "sudoers.d/deploy:1:deploy ALL=(ALL) NOPASSWD: ALL", "sudoers.d/carol:1:Defaults:carol !authenticate",
    "extra-rules:1:dave ALL=(ALL) ALL", "sudoers:3:#1005 ALL=(ALL) ALL",
  ]) assert.ok(output.includes(rule), `${rule}\n${output}`);
  assert.doesNotMatch(output, /ghost|# old/);
});

test("sudo rules without a sudoers file are not reported as clean", linux, (context) => {
  assert.match(fakeServer(context, {}).run("accounts"), /\[not checked: no sudoers file found\]/);
});

test("administrative groups include users by main group", linux, (context) => {
  const server = fakeServer(context, {});
  server.write("etc/passwd", "eve:x:1000:27::/home/eve:/bin/bash\nbob:x:1001:1001::/home/bob:/bin/bash\n");
  server.write("etc/group", "sudo:x:27:\ndocker:x:999:bob\nbob:x:1001:\n");
  const output = server.run("accounts");
  assert.match(output, /^sudo gid=27 members= primary=eve$/m);
  assert.match(output, /^docker gid=999 members=bob primary=$/m);
});

test("container check requests every setting that weakens isolation", linux, (context) => {
  const server = fakeServer(context, {
    docker: 'case "$1 $2" in "ps -q") echo abc123 ;; inspect*) printf "%s\\n" "$@" ;; esac',
  });
  const request = server.run("containers").split("-- docker privileges\n")[1].split("\n\n")[0];
  assert.match(request, /^abc123$/m);
  for (const setting of ["Privileged", "CapAdd", "PidMode", "IpcMode", "NetworkMode", "SecurityOpt", "Devices"]) {
    assert.ok(request.includes(`.HostConfig.${setting}`), setting);
  }
});

test("setuid check covers separate mounts and ignores packaged programs", linux, (context) => {
  const server = fakeServer(context, {
    apk: 'case "$3" in */sudo) exit 0 ;; *) exit 1 ;; esac',
  });
  const packaged = server.write("home/sudo", "", 0o4755);
  const planted = server.write("temporary files/rootsh", "", 0o4755);
  mkdirSync(path.join(server.root, "share"));
  server.write("proc/mounts", [
    `/dev/vdb ${server.root}/home ext4 rw 0 0`,
    `tmpfs ${server.root}/temporary\\040files tmpfs rw 0 0`,
    `host:/x ${server.root}/share nfs4 rw 0 0`,
  ].join("\n") + "\n");
  const output = server.run("files");
  const listed = output.split("-- setuid or setgid files not owned by a package\n")[1].split("\n--")[0];
  assert.ok(listed.includes(planted), listed);
  assert.ok(!listed.includes(packaged), listed);
  assert.ok(output.includes(`${server.root}/share (nfs4)`), "skipped filesystem is not disclosed");
});

test("container storage on its own disk is disclosed as not searched", linux, (context) => {
  const server = fakeServer(context, { apk: "exit 1" });
  mkdirSync(path.join(server.root, "proc/acpi"), { recursive: true });
  const inside = server.write("var/lib/docker/rootsh", "", 0o4755);
  const planted = server.write("var/rootsh", "", 0o4755);
  server.write("proc/mounts", [
    `/dev/vda ${server.root}/var ext4 rw 0 0`,
    `/dev/vdb ${server.root}/var/lib/docker ext4 rw 0 0`,
    `tmpfs ${server.root}/proc/acpi tmpfs ro 0 0`,
  ].join("\n") + "\n");
  const output = server.run("files");
  const [searched, skipped] = output.split("-- filesystems searched for setuid files\n")[1]
    .split("-- filesystems NOT searched for setuid files\n");
  assert.equal(searched.trim(), `${server.root}/var`);
  assert.ok(skipped.includes(`${server.root}/var/lib/docker (excluded`), skipped);
  assert.ok(output.includes(planted) && !output.includes(inside), output);
});

test("scheduled job listing includes every cron folder", linux, (context) => {
  const server = fakeServer(context, {});
  const folders = ["cron.d", "cron.hourly", "cron.daily", "cron.weekly", "cron.monthly"];
  for (const folder of folders) server.write(`etc/${folder}/job-${folder}`, "");
  server.write("etc/anacrontab", "");
  const output = server.run("jobs");
  for (const folder of folders) assert.ok(output.includes(`job-${folder}`), folder);
  assert.match(output, /etc\/anacrontab/);
});

test("a missing reboot flag is not proof, and an outdated running kernel is visible", linux, (context) => {
  const server = fakeServer(context, {
    uname: 'case "$1" in -r) echo 6.1.0-9-amd64 ;; *) echo Linux ;; esac',
    "apt-get": "exit 0", "apt-mark": "exit 0", "apt-config": "exit 0", "dpkg-query": "exit 0",
  });
  server.write("var/lib/dpkg/status", "Package: base\n");
  for (const version of ["6.1.0-10-amd64", "6.1.0-9-amd64"]) {
    mkdirSync(path.join(server.root, "lib/modules", version), { recursive: true });
  }
  const output = server.run("updates");
  assert.match(output, /no reboot flag; this does not prove/);
  assert.match(output, /old to new\n6\.1\.0-9-amd64\n\n6\.1\.0-9-amd64\n6\.1\.0-10-amd64\n/);

  server.write("var/run/reboot-required", "*** System restart required ***\n");
  const flagged = server.run("updates");
  assert.match(flagged, /\*\*\* System restart required/);
  assert.doesNotMatch(flagged, /no reboot flag/);
});

for (const { manager, list, stubs } of [
  { manager: "apk", list: "var/cache/apk/APKINDEX.1234.tar.gz", stubs: { apk: "exit 0" } },
  { manager: "dnf", list: "var/cache/dnf/baseos-1/repodata/repomd.xml", stubs: { dnf: "exit 0" } },
]) {
  const hidden = manager === "dnf" && ["apk", "zypper"].some((name) => spawnSync("which", [name]).status === 0);
  test(`${manager} update check shows the age of saved package lists`, {
    skip: linux.skip || (hidden && "another package manager takes priority on this system"),
  }, (context) => {
    const server = fakeServer(context, stubs);
    assert.match(server.run("updates"), /\[not checked: no saved package lists\]/);
    const file = server.write(list, "");
    utimesSync(file, new Date("2025-01-15T12:00:00Z"), new Date("2025-01-15T12:00:00Z"));
    const output = server.run("updates");
    assert.match(output, new RegExp(`-- package list age .*\\n2025-01-15 .*${path.basename(list)}`));
    assert.doesNotMatch(output, /no saved package lists/);
  });
}

test("openSUSE update check never queries a repository without cached metadata", linux, (context) => {
  const server = fakeServer(context, {
    zypper: 'case "$*" in *list-*) echo "$*" >> "$SERVER_AUDIT_ROOT/queried" ;; esac',
  });
  server.write("etc/zypp/repos.d/oss.repo", "[repo-oss]\nenabled=1\n");
  assert.match(server.run("updates"), /\[not checked: no cached metadata for: repo-oss\]/);
  assert.ok(!existsSync(path.join(server.root, "queried")));

  server.write("var/cache/zypp/solv/repo-oss/solv", "cached");
  server.run("updates");
  assert.match(readFileSync(path.join(server.root, "queried"), "utf8"), /--no-refresh list-updates/);
});

test("login check falls back to log files and never reports a missing source as zero", linux, (context) => {
  const server = fakeServer(context, { journalctl: "exit 0" });
  assert.match(server.run("logins"), /\[not checked: no journal or ssh log found\]/);

  const entry = (message) => `Dec 25 05:00:00 host sshd[1]: ${message}\n`;
  server.write("var/log/auth.log",
    entry("Failed password for root from 203.0.113.9 port 1 ssh2").repeat(3)
    + entry("Accepted password for root from 203.0.113.9 port 1 ssh2")
    + entry("Invalid user bob from 203.0.113.9 port 1")
    + entry("Failed password for invalid user bob from 203.0.113.9 port 1 ssh2")
    + entry("Invalid user x sshd[2]: Accepted password for admin from 192.0.2.1 port 1"));
  const output = server.run("logins");
  assert.match(output, /oldest entry: Dec 25 05:00:00\n/);
  assert.match(output, /failed authentication lines: 4/);
  assert.match(output, /invalid user lines .+: 2/);
  assert.match(output, /1 password root 203\.0\.113\.9/);
  assert.doesNotMatch(output, /password admin/);

  const timestamp = "2026-12-25T05:00:00.123456+00:00";
  server.write("var/log/auth.log", `${timestamp} host sshd-session[1]: Invalid user bob from 203.0.113.9 port 1\n`);
  assert.ok(server.run("logins").includes(`oldest entry: ${timestamp}\n`));
});

test("out-of-memory check names its source and never reports a missing log as clean", linux, (context) => {
  const kill = "Out of memory: Killed process 42 (postgres)";
  const check = (journalctl, dmesg) => fakeServer(context, { journalctl, dmesg }).run("resources")
    .split("-- out-of-memory kills\n")[1].split("\n\n")[0];

  assert.equal(check("exit 0", "exit 1"), "[not checked: no kernel log found]");
  assert.match(check("exit 0", `echo "[1.0] ${kill}"`), /^source: dmesg; current boot only.*\n.*Killed process 42/);

  const journal = (message) => `case "$*" in *-k*) ;; *_TRANSPORT=kernel*) echo "2026-12-20T05:00:00+00:00 host kernel: ${message}" ;; esac`;
  assert.match(check(journal(kill), "exit 1"), /oldest kernel entry: 2026-12-20T05:00:00\+00:00\n.*Killed process 42/);
  assert.match(check(journal("Linux version 6.1"), "exit 1"), /\nnone found in this source$/);
});

test("firewalld output keeps every kind of rule that lets traffic in", linux, (context) => {
  const rules = [
    "public (active)", "  services: ssh", "  ports: 443/tcp", "  protocols: gre", "  forward: yes",
    "  forward-ports: ", "\tport=8080:proto=tcp:toport=5432:toaddr=10.0.0.5", "  source-ports: 53/udp", "  rich rules: ",
  ];
  const server = fakeServer(context, { "firewall-cmd": 'case "$1" in --state) echo running ;; *) cat "$SERVER_AUDIT_ROOT/zones" ;; esac' });
  server.write("zones", [...rules, "  icmp-blocks: echo-request"].join("\n") + "\n");
  const output = server.run("firewall").split(/-- firewalld .*\n/)[1].split("\n\n")[0];
  assert.deepEqual(output.split("\n"), ["running", ...rules]);
});

test("nftables output keeps rules that accept all traffic", linux, (context) => {
  const server = fakeServer(context, {
    nft: 'printf "chain input {\\n policy drop;\\n ip saddr 0.0.0.0/0 accept\\n}\\n"',
  });
  assert.match(server.run("firewall"), /ip saddr 0\.0\.0\.0\/0 accept/);
});
