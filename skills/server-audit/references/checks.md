# Check guide

How to judge the output of `scripts/collect.sh`. Each section says what counts as
a finding and what commonly causes a wrong one.

## system and updates

- **Finding:** pending security updates, an operating system past its support
  date, automatic security updates missing or disabled, or a pending reboot for a
  kernel or core library fix. Check the support date against the vendor's page.
- Old package lists make a server look up to date. Check the list age first. A
  refresh with `apt-get update` changes only package metadata, but it is still a
  write; during a read-only audit, report the age instead.
- An installed `unattended-upgrades` package is not enough. The periodic settings
  must be `"1"` and the timer enabled.
- A missing reboot flag proves nothing, because optional packages create it. Compare
  the running kernel with the newest installed kernel of the same type. If the
  running one is older, a reboot is pending. In a container, the host sets the kernel.
- Held packages can block security fixes. Ask why they are held.

## ssh

- Judge the effective settings from `sshd -T`, not single lines in files. The
  first value read wins, and drop-in files usually load before the main file.
- `Match` blocks can override those settings for some users or addresses. Check
  a case with `sshd -T -C user=NAME,host=HOST,addr=ADDRESS`.
- **Finding:** `passwordauthentication yes` on a reachable port, or
  `kbdinteractiveauthentication yes` when it still allows a plain password.
- Older versions also print `challengeresponseauthentication`. When it is `yes`,
  `KbdInteractiveAuthentication no` in the file has no effect.
- **Finding:** `permitrootlogin yes` with password logins enabled. The value
  `prohibit-password` or `without-password` allows root by key only; that is
  Low, or acceptable when root by key is the only administrative access.
- Port 22 is not a finding. Another port reduces log noise, not risk.
- On systems with an active `ssh.socket`, the socket controls the listening port.
- Keys nobody recognizes, or key files writable by other users, are findings.
- A key on a `nologin` account still works. It gives no shell, but it can open a
  tunnel to services on loopback. Ask why a service account has a key.
- The key list covers local accounts only. Check `Match` blocks, directory accounts,
  `AuthorizedKeysCommand`, and `TrustedUserCAKeys` separately when they are in use.

## accounts

- **Finding:** a second account with uid 0, an empty password, or an unknown
  account with a login shell.
- Users whose main group is an administrative group are also members.
- A `sudo` rule can name any other group with `%GROUP`. Find its members with
  `getent group GROUP`, and check `/etc/passwd` for users with that group number.
- Members of `docker`, `lxd`, `incus`, and `libvirt` can become root. Treat them
  as administrators.
- A user can have `sudo` access through a direct rule, without an administrative
  group. Compare every rule with the accounts that should have it.
- `NOPASSWD` and `Defaults !authenticate` both mean that no password is needed.
- Rules from a directory service are not listed. Check `/etc/nsswitch.conf` for a
  `sudoers` line that names `sss` or `ldap`.
- `NOPASSWD: ALL` is common for cloud and deployment users. Rate it by who can
  use that account. A narrow rule for one command is usually fine, unless the
  command can run a shell or write any file.

## firewall and ports

- Read the two sections together. A port is exposed when a service listens on a
  non-loopback address **and** no firewall blocks it.
- `127.0.0.1` and `[::1]` are local only. `0.0.0.0`, `*`, and `[::]` mean every
  interface. Check IPv6 separately; it is often left open.
- An installed firewall is not an active one. Look for a default `deny` or
  `drop` on incoming traffic. An `ACCEPT` policy with no rules filters nothing.
- In `firewalld`, `services`, `ports`, `protocols`, `source-ports`, `forward-ports`,
  and `rich rules` can all let traffic in. A forwarded port can expose another machine.
- A provider firewall may filter traffic before it reaches the server. When its
  state is unknown, say so and lower the certainty, not the evidence.
- **Critical when reachable without strong authentication:** databases, Redis,
  Memcached, Elasticsearch, the Docker API on 2375, and admin panels.

## containers

- Docker publishes ports with its own firewall rules, so `ufw` does not block
  them. `0.0.0.0:5432->5432` is exposed even when `ufw` denies incoming traffic.
- **Finding:** `privileged=true`, a mounted `docker.sock`, or a host path such as
  `/` or `/etc` mounted in a container that handles outside input.
- **Finding:** `cap_add` with `ALL`, `SYS_ADMIN`, `SYS_PTRACE`, `SYS_MODULE`, or
  `NET_ADMIN` without a clear need; `pid=host`; `unconfined` in `security`; or a
  mapped disk or memory device. These can give a container near-full control of
  the server, even when `privileged=false`. Names can start with `CAP_`.
- An empty `user=` means the image default, often root. That is Low by itself.

## bans and logins

- Failed logins are normal on any public server. They matter when password login
  is enabled, or when a success follows many failures from the same address.
- Check the source and its oldest entry. A journal that is cleared at reboot covers
  only the time since then. `[not checked]` means unknown, not zero.
- Review accepted logins. Any `password` method, unknown address, or unexpected
  user deserves a question.
- With key-only SSH, missing fail2ban is Low. With password login, it is High.
- A ban works only if it covers the real SSH port. Compare the jail's `port` with
  the `sshd` port. The name `ssh` means 22. An `allports` action covers every port.
- A jail that reads a missing or empty log file bans nobody, even when active.

## services and resources

- Report failed units with their cause from `journalctl -u UNIT`.
- Report a service only when it is unneeded and exposed, or broken.
- **Disk or inodes:** Medium from about 80%, High from about 90%. Check growth.
- **Memory:** use `available`, not `used`; Linux uses free memory for caches.
  Low available memory, heavy swap use, or out-of-memory kills are findings. For
  kills, check the source and its oldest entry; earlier kills are unknown.
- **Load:** compare with the core count. One reading is a snapshot, not a trend.

## files

- When the output says that package ownership was not checked, the list contains
  every setuid file, including normal ones such as `sudo`. It is not evidence of
  a compromise. Verify unfamiliar files one at a time.
- Report every filesystem that was not searched as a coverage gap.
- An unowned setuid file in a normal program folder may come from a manual
  install. An unowned setuid shell, or one in `/tmp` or a home folder, is a
  sign of compromise.
- World-writable files in `/etc` or in a path that root runs are High.
- Certificates and public keys can be readable by everyone. Confirm that a
  `.pem` file is a private key by its header line only.

## kernel, jobs, and certs

- Kernel settings are Low unless they enable a specific attack here.
- `ip_forward = 1` is required by Docker and VPNs.
- Investigate timers or cron files that nobody recognizes. Do not print their
  contents without removing secrets.
- A certificate with under 21 days left suggests that renewal is failing.
- Look for a backup job. If none is visible, ask whether backups run elsewhere
  and when a restore was last tested.
