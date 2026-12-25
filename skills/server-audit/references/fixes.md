# Fix guide

## Routine and guarded fixes

**Routine:** reversible, with no effect on access or running services.

- Refresh package lists.
- Correct a file mode, but only after you confirm which accounts and services read
  the file and that they keep access. Record the old mode first.

**Guarded:** needs approval for that exact change.

- Any change to SSH, sudo, accounts, keys, passwords, or network settings.
- Turning on a firewall or changing its rules.
- Adding or changing a fail2ban jail; it can ban users and deployment servers.
- Any file mode change when you do not know what reads the file.
- Installing package upgrades or turning on automatic updates. Both can restart
  services; automatic updates install all pending security updates on the next run.
- Rebooting, or restarting a database, container, or public service.
- Changing which address or port a service uses.
- Removing packages, files, logs, containers, or volumes.

When unsure, treat the fix as guarded.

## Before any change

1. Keep the current session open until the end. If you connect over SSH, use a
   separate connection for tests.
2. Copy each file you will edit to a root-only folder outside the service's
   configuration folder, such as `/root/server-audit-backup/<timestamp>/`. A copy
   left in a drop-in folder can be loaded as configuration.
3. For access changes, ask whether the provider offers a recovery console.

## Automatic rollback for access changes

Use a timer that undoes the change unless you cancel it. Create it **before**
the change, and test that its command is correct:

```sh
systemd-run --unit=server-audit-rollback --on-active=10min /bin/sh -c 'UNDO_COMMAND'
```

After a **new** login from outside the server works, cancel it:

```sh
systemctl stop server-audit-rollback.timer
```

A login from the server to itself does not prove outside access. When the agent
runs on the server, ask the user to open a new connection and confirm. If nobody
confirms, let the rollback run, then verify the restored state.

After a rollback runs, check it with `systemctl status server-audit-rollback.service`.
If it failed, restore the previous state from the open session. A failed rollback
also blocks the next timer with the error `already loaded`. After you confirm the
restored state, clear it:

```sh
systemctl reset-failed server-audit-rollback.service
```

If a timer cannot be created, do not make the change without explicit approval of that risk.

## SSH

1. Confirm that a named, non-root user can log in with a key and use `sudo`, in a
   new connection. Without this, do not disable passwords or root login. If root
   by key is the only access, keep it until another account is proven.
2. Check automated users, such as deployment and backup jobs, that need access.
3. Choose where to put the settings. The first value wins, so they must load first:

   ```text
   PasswordAuthentication no
   KbdInteractiveAuthentication no
   PermitRootLogin prohibit-password
   ```

   Use `PermitRootLogin no` only when no one needs root by key. Keep
   `KbdInteractiveAuthentication` when it provides a second factor. If `sshd -T`
   prints `challengeresponseauthentication`, this is an older version. Then also
   set `ChallengeResponseAuthentication no`, or the line above has no effect.

   **The main file has an `Include` for `/etc/ssh/sshd_config.d/*.conf` near the
   top:** use the drop-in `/etc/ssh/sshd_config.d/00-server-audit.conf`. Make sure
   that no other file sorts before it.

   **It has no such `Include`, as on RHEL 8:** drop-ins are ignored without an
   error. Back up `/etc/ssh/sshd_config`, then put the settings at the top of that
   file, above every `Match` block.
4. Start the rollback with the matching undo command before you write the settings.
   The service is `ssh` on Debian and Ubuntu, and `sshd` on most other systems:

   ```sh
   # Drop-in
   rm -f /etc/ssh/sshd_config.d/00-server-audit.conf && sshd -t && systemctl reload SERVICE
   # Main file
   cp -a BACKUP_FOLDER/sshd_config /etc/ssh/sshd_config && sshd -t && systemctl reload SERVICE
   ```

5. Run `sshd -t`. Confirm that `sshd -T` shows every new value; a valid file can
   still be ignored. Reload only if both checks pass, then test a new login.

Do not change the port as a security fix. If the user wants another port, open it
in every firewall first, handle `ssh.socket` when it is active, update the
fail2ban jail and the SELinux port label, and keep the old port until the new one
works.

## Firewall

1. List the ports that must stay reachable from the `ports` section, including
   the **real** SSH port, IPv6, VPN, and UDP services. Confirm the list.
2. Use the firewall tool that is already in place. Never run two together.
3. Start the rollback, then allow SSH before enabling anything. For `ufw`, check
   `ufw status` first, because the undo command depends on it.

   **Inactive before:** the undo command is `ufw --force disable`.

   **Active before:** never use `disable` as the undo; it removes all protection.
   Back up the current rules, then use the restore line as the undo command:

   ```sh
   cp -a /etc/ufw/user.rules /etc/ufw/user6.rules /etc/default/ufw BACKUP_FOLDER/
   # Undo command
   cd BACKUP_FOLDER && cp -a user.rules user6.rules /etc/ufw/ && cp -a ufw /etc/default/ufw && ufw reload
   ```

   Then apply the rules:

   ```sh
   ufw allow SSH_PORT/tcp
   ufw allow 80/tcp && ufw allow 443/tcp   # only when used
   ufw default deny incoming
   ufw --force enable
   ```

4. For an active `firewalld`, record the current rules, then change only the
   running rules. The undo command reverses each change you make, and nothing else:

   ```sh
   firewall-cmd --get-active-zones            # find the zone in use
   firewall-cmd --zone=ZONE --list-all        # record this before the change
   firewall-cmd --zone=ZONE --remove-port=UNNEEDED_PORT/tcp
   # Undo command
   firewall-cmd --zone=ZONE --add-port=UNNEEDED_PORT/tcp
   ```

   If the SSH port is not open, add it first. If it is already open, leave it out
   of the undo command, or the undo will close it. A service entry can also open a
   port.

   After the new login works, run each change again with `--permanent` to save it.
   Never use `firewall-cmd --reload` as the undo; it discards every unsaved rule,
   which can include the SSH port. Never save with `--runtime-to-permanent`; it
   makes temporary bans permanent.
5. For an inactive `firewalld`, add the ports before starting it. The undo command
   is `systemctl disable --now firewalld`:

   ```sh
   firewall-offline-cmd --add-port=SSH_PORT/tcp
   systemctl enable --now firewalld
   ```

   Starting it can disturb Docker networking. Check container access afterward.
6. Test a new login and each public service from outside.

**Docker ports** bypass `ufw`. Publish the port on loopback instead, such as
`127.0.0.1:5432:5432`, or remove the mapping when only other containers use it.
This recreates the container: confirm first that its data is in a volume.

## Exposed service

Bind it to loopback or a private address, and require authentication. Find its
clients first with `ss -tnp`; other servers may depend on it. If it was reachable
without authentication, treat its data and credentials as possibly exposed.

## Updates

Before you turn on automatic updates, show the pending updates and name the
services that may restart. Keep automatic reboots off unless the user wants them.

- **Debian and Ubuntu:** install `unattended-upgrades`, set
  `APT::Periodic::Update-Package-Lists "1";` and
  `APT::Periodic::Unattended-Upgrade "1";` in
  `/etc/apt/apt.conf.d/20auto-upgrades`, then run `unattended-upgrade --dry-run`.
- **RHEL family:** install `dnf-automatic`, set `upgrade_type = security` and
  `apply_updates = yes` in `/etc/dnf/automatic.conf`, then enable
  `dnf-automatic.timer`. Fedora with dnf5 uses the package
  `dnf5-plugin-automatic` and `dnf5-automatic.timer` instead.
- **`yum`-only systems, such as CentOS 7:** these are usually past their support
  date. Report migration to a supported release as the fix.
- **openSUSE:** `zypper patch --category security` installs security patches.
- **Arch:** only a full `pacman -Syu` is supported. Never run `pacman -Sy` alone.
- **Alpine:** `apk upgrade` installs updates for the current release.
- Before installing upgrades, show the package list and name the services that
  may restart. Confirm a recent backup or snapshot. Keep existing configuration
  files, and never start a release upgrade as part of this work.
- Schedule reboots with the user. Afterward, check failed units, containers,
  and public services.

## Fail2ban

Ask which addresses must never be banned, such as the user's own address and
deployment servers. Put local settings in `/etc/fail2ban/jail.d/server-audit.local`:

```ini
[sshd]
enabled = true
port = SSH_PORT
backend = systemd
ignoreip = 127.0.0.1/8 ::1 USER_ADDRESS
```

The `systemd` backend is needed when the server has no `/var/log/auth.log`; on
Debian and Ubuntu it requires `python3-systemd`. Validate with
`fail2ban-client -t`, restart the service, and check `fail2ban-client status sshd`.

## Accounts, files, and space

- Lock an unneeded account with `usermod --lock --expiredate 1 NAME`; do not
  delete it. A lock without the expiry still allows key logins.
- Edit sudo rules only with `visudo -f FILE`, and keep a root session open.
- Before removing a setuid bit or changing a mode, find what uses the file.
- For a full disk, identify the largest consumers and report them. Deleting logs,
  images, or volumes is guarded; `docker system prune --volumes` can delete data.
- If a secret file was readable by everyone, correct the mode and recommend
  replacing the secret.
