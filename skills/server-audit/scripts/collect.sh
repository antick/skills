#!/bin/sh
# Collect read-only security and health evidence from a Linux server.
#
# Usage: collect.sh [section ...]      (default: every section)
# Remote: ssh HOST 'sudo -n sh -s' < collect.sh
#         ssh HOST 'sudo -n sh -s -- ssh ports' < collect.sh
#
# Sections: system ssh accounts firewall ports containers updates bans logins
#           services resources files kernel jobs certs
#
# Prints evidence, not verdicts. Changes no settings and contacts no external
# service. Package tools such as dnf may still update their own logs and caches.
# Secret values are never printed, only paths, names, and counts. Without root,
# root-only checks are marked "not checked".
#
# Tests set SERVER_AUDIT_ROOT to read mounts, logs, and package databases from
# another folder.

ALL="system ssh accounts firewall ports containers updates bans logins services resources files kernel jobs certs"
MAX_LINES=80
LIMIT=40

PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin"
LC_ALL=C
SYSTEMD_PAGER=
ROOT=${SERVER_AUDIT_ROOT:-}
# Snap and container storage holds copies of normal setuid programs.
EXCLUDED="$ROOT/snap $ROOT/var/lib/docker $ROOT/var/lib/containerd $ROOT/var/lib/containers $ROOT/run/docker $ROOT/run/containerd"
export PATH LC_ALL SYSTEMD_PAGER ROOT EXCLUDED

# run LABEL SHELL_COMMAND: print bounded output and any failure status.
# Stdin is closed so that commands cannot consume a script piped to "sh -s".
run() {
  printf '\n-- %s\n' "$1"
  output=$(timeout "$LIMIT" sh -c "$2" </dev/null 2>&1)
  status=$?
  if [ -n "$output" ]; then
    total=$(printf '%s\n' "$output" | wc -l)
    printf '%s\n' "$output" | head -n "$MAX_LINES"
    [ "$total" -le "$MAX_LINES" ] || echo "[truncated: $((total - MAX_LINES)) more lines]"
  else
    echo "[no output]"
  fi
  case $status in
    0) ;;
    124|143) echo "[incomplete: timed out after ${LIMIT}s]" ;;
    *) echo "[exit $status]" ;;
  esac
}

# need TOOL LABEL COMMAND: run only when TOOL exists.
need() {
  if command -v "$1" >/dev/null 2>&1; then run "$2" "$3"
  else printf '\n-- %s\n[not installed: %s]\n' "$2" "$1"; fi
}

# root TOOL LABEL COMMAND: like need, but requires root.
root() {
  if [ "$(id -u)" -eq 0 ]; then need "$@"
  else printf '\n-- %s\n[not checked: needs root]\n' "$2"; fi
}

# Print the package manager that owns this system. A package tool can be installed
# on a foreign distribution, so check for its database as well as its command.
package_manager() {
  if [ -s "$ROOT/var/lib/dpkg/status" ] && command -v apt-get >/dev/null 2>&1; then echo apt
  elif [ -d "$ROOT/var/lib/pacman/local" ] && command -v pacman >/dev/null 2>&1; then echo pacman
  elif command -v apk >/dev/null 2>&1; then echo apk
  elif command -v zypper >/dev/null 2>&1; then echo zypper
  elif command -v dnf >/dev/null 2>&1; then echo dnf
  elif command -v yum >/dev/null 2>&1; then echo yum
  fi
}

section_system() {
  run "os" "grep -E '^(PRETTY_NAME|ID|VERSION_ID)=' /etc/os-release"
  run "kernel and uptime" "uname -sr; uptime"
  need systemd-detect-virt "virtualization" "systemd-detect-virt"
  need timedatectl "clock" "timedatectl show -p Timezone -p NTPSynchronized"
}

# List "account|shell|key file" for each passwd entry and AuthorizedKeysFile
# pattern, expanding %u, %U, %h, and %% as sshd does.
KEY_PATHS='
  BEGIN { count = split(ENVIRON["KEY_PATTERNS"], patterns, " ") }
  {
    for (i = 1; i <= count; i++) {
      pattern = patterns[i]
      if (pattern == "none") continue
      if (pattern ~ /^\// && pattern !~ /%/) {
        if (NR == 1) print "(every account)|any|" pattern
        continue
      }
      path = ""
      for (j = 1; j <= length(pattern); j++) {
        char = substr(pattern, j, 1)
        if (char == "%") {
          char = substr(pattern, ++j, 1)
          if (char == "u") char = $1
          else if (char == "U") char = $3
          else if (char == "h") char = $6
        }
        path = path char
      }
      if (path !~ /^\//) path = $6 "/" path
      print $1 "|" $7 "|" path
    }
  }'

section_ssh() {
  root sshd "effective sshd settings" "sshd -T | grep -Ei '^(port|listenaddress|permitrootlogin|passwordauthentication|kbdinteractiveauthentication|challengeresponseauthentication|pubkeyauthentication|authenticationmethods|permitemptypasswords|maxauthtries|allowusers|allowgroups|denyusers|denygroups|x11forwarding|allowtcpforwarding|authorizedkeysfile|authorizedkeyscommand|trustedusercakeys|usepam) '"
  root grep "Include and Match lines (Match overrides are not in the settings above)" "grep -rnEi '^[[:space:]]*(include|match)[[:space:]]' /etc/ssh/sshd_config /etc/ssh/sshd_config.d"
  need systemctl "socket activation" "systemctl is-active ssh.socket sshd.socket; systemctl show ssh.socket -p Listen"
  KEY_PATTERNS=$(sshd -T 2>/dev/null | awk 'tolower($1) == "authorizedkeysfile" {$1 = ""; print}')
  KEY_SOURCE="from sshd settings"
  [ -n "$KEY_PATTERNS" ] || { KEY_PATTERNS=".ssh/authorized_keys .ssh/authorized_keys2"; KEY_SOURCE="defaults; sshd settings unavailable"; }
  export KEY_PATTERNS KEY_SOURCE KEY_PATHS
  root awk "authorized keys for all local accounts (a nologin account can still open tunnels)" 'echo "locations ($KEY_SOURCE):" $KEY_PATTERNS
  sshd -T 2>/dev/null | grep -i "^authorizedkeyscommand " | grep -vi " none$" && echo "[not checked: keys from AuthorizedKeysCommand]"
  awk -F: "$KEY_PATHS" "$ROOT/etc/passwd" | while IFS="|" read -r user shell file; do
    [ -f "$file" ] || continue
    echo "$user keys=$(grep -cvE "^[[:space:]]*(#|$)" "$file") shell=$shell mode=$(stat -c %a "$file") owner=$(stat -c %U "$file") $file"
  done; true'
}

# Print the active lines of the sudoers file and of every file it includes. In
# sudoers, "#include", "#includedir", and "#<uid>" are not comments. Like sudo,
# skip files in an included folder whose names contain "." or end in "~".
SUDO_RULES='
  show() (
    [ "$2" -lt 10 ] || { echo "[incomplete: includes nested too deeply at $1]"; exit; }
    [ -f "$1" ] || { echo "[not found: $1]"; exit; }
    grep -nHE "^[[:space:]]*([^#[:space:]]|#include(dir)?[[:space:]]|#[0-9])" "$1"
    sed -nE "s/^[[:space:]]*[@#](include|includedir)[[:space:]]+\"?([^\"]*[^\"[:space:]])\"?[[:space:]]*$/\1 \2/p" "$1" |
      while read -r kind target; do
        case $target in /*) ;; *) target=$(dirname "$1")/$target ;; esac
        if [ "$kind" = include ]; then show "$target" $(($2 + 1)); continue; fi
        for file in "$target"/*; do
          case ${file##*/} in *.*|*~) continue ;; esac
          [ ! -f "$file" ] || show "$file" $(($2 + 1))
        done
      done
  )
  main="$ROOT/etc/sudoers"
  [ -f "$main" ] || main="$ROOT/usr/etc/sudoers"
  if [ -f "$main" ]; then show "$main" 0; else echo "[not checked: no sudoers file found]"; fi'

# /etc/group does not list users who have the group as their main group in passwd.
ADMIN_GROUPS='awk -F: "
  FNR == NR { primary[\$4] = primary[\$4] \" \" \$1; next }
  \$1 ~ /^(sudo|wheel|admin|docker|lxd|incus|libvirt)\$/ { print \$1 \" gid=\" \$3 \" members=\" \$4 \" primary=\" substr(primary[\$3], 2) }
" "$ROOT/etc/passwd" "$ROOT/etc/group"'

section_accounts() {
  run "accounts with uid 0" "awk -F: '\$3 == 0 {print \$1}' /etc/passwd"
  run "accounts with a login shell" "awk -F: '\$7 !~ /(nologin|false|sync|halt|shutdown)\$/ {print \$1, \"uid=\" \$3, \$7}' /etc/passwd"
  root awk "accounts with an empty password" "awk -F: '\$2 == \"\" {print \$1}' /etc/shadow"
  root awk "accounts with a usable password" "awk -F: '\$2 ~ /^[\$]/ {print \$1}' /etc/shadow"
  run "administrative groups (primary: users whose main group it is)" "$ADMIN_GROUPS"
  root grep "sudo rules (NOPASSWD and !authenticate need no password)" "$SUDO_RULES"
}

section_firewall() {
  MAX_LINES=300
  root ufw "ufw" "ufw status verbose"
  root firewall-cmd "firewalld zones (ICMP settings omitted)" "firewall-cmd --state && firewall-cmd --list-all-zones | grep -vE '^[[:space:]]*icmp-block'"
  root nft "nftables ruleset (set contents omitted when supported)" "nft -t list ruleset 2>/dev/null || nft list ruleset"
  root iptables "iptables IPv4 filter (ufw internal chains omitted)" "iptables -S | grep -vE '^-[AN] ufw6?-(before|after|reject|track|logging|skip|not)'"
  root ip6tables "iptables IPv6 filter (ufw internal chains omitted)" "ip6tables -S | grep -vE '^-[AN] ufw6?-(before|after|reject|track|logging|skip|not)'"
  MAX_LINES=80
}

section_ports() {
  need ss "listening sockets (compare the local address: loopback is not exposed)" "ss -Htulpn"
  need ip "addresses" "ip -br addr"
}

section_containers() {
  for engine in docker podman; do
    need "$engine" "$engine containers" "$engine ps --format '{{.Names}} | {{.Image}} | {{.Status}} | {{.Ports}}'"
    if command -v "$engine" >/dev/null 2>&1; then
      run "$engine privileges" "$engine ps -q | xargs -r $engine inspect --format '{{.Name}} privileged={{.HostConfig.Privileged}} network={{.HostConfig.NetworkMode}} pid={{.HostConfig.PidMode}} ipc={{.HostConfig.IpcMode}} cap_add={{.HostConfig.CapAdd}} security={{range .HostConfig.SecurityOpt}}{{printf \"%.60s\" .}} {{end}} devices={{range .HostConfig.Devices}}{{.PathOnHost}} {{end}} user={{.Config.User}} restart={{.HostConfig.RestartPolicy.Name}} mounts={{range .Mounts}}{{.Source}} {{end}}'"
    fi
  done
  run "docker socket permissions" "ls -l /var/run/docker.sock"
}

# list_age NAME FOLDER...: print the dates of saved package lists called NAME.
list_age() {
  pattern=$1; shift
  need find "package list age (old lists hide pending updates)" "lists=\$(find $* -name '$pattern' -exec stat -c '%y %n' {} + 2>/dev/null | sort); echo \"\${lists:-[not checked: no saved package lists]}\""
}

section_updates() {
  manager=$(package_manager)
  if [ "$manager" = apt ]; then
    run "package list age (old lists hide pending updates)" "stat -c '%y %n' /var/lib/apt/periodic/update-success-stamp /var/lib/apt/lists"
    run "pending apt upgrades" "apt-get -s -o Debug::NoLocking=1 dist-upgrade | grep '^Inst' || true"
    run "pending security upgrades (count)" "apt-get -s -o Debug::NoLocking=1 dist-upgrade | grep '^Inst' | grep -ci security || true"
    run "held packages" "apt-mark showhold"
    run "automatic upgrade settings" "apt-config dump | grep -E '^(APT::Periodic|Unattended-Upgrade::(Automatic-Reboot|Allowed-Origins|Origins-Pattern))'"
    run "automatic upgrade package and timer" "dpkg-query -W -f '\${Package} \${Status}\n' unattended-upgrades; systemctl is-enabled apt-daily.timer apt-daily-upgrade.timer"
    run "reboot required" "if [ -e $ROOT/var/run/reboot-required ]; then cat $ROOT/var/run/reboot-required*; else echo 'no reboot flag; this does not prove that no reboot is needed, so compare the kernels below'; fi"
  elif [ "$manager" = dnf ] || [ "$manager" = yum ]; then
    security=--security
    [ "$manager" = dnf ] || security=security
    list_age repomd.xml "$ROOT/var/cache/dnf" "$ROOT/var/cache/libdnf5" "$ROOT/var/cache/yum"
    run "pending updates from cached metadata (exit 100 means updates exist)" "$manager -q -C check-update"
    run "pending security advisories from cached metadata" "$manager -q -C updateinfo list $security"
    need systemctl "automatic upgrade timers and services" "systemctl list-timers --all 'dnf*'; systemctl is-enabled yum-cron"
    need needs-restarting "reboot required (exit 1 means yes)" "needs-restarting -r"
  elif [ "$manager" = zypper ]; then
    # Even with --no-refresh, zypper downloads metadata for an uncached repository.
    uncached=$(awk '/^\[/ {alias=substr($0, 2, length($0) - 2)} /^enabled=1/ {print alias}' "$ROOT"/etc/zypp/repos.d/*.repo 2>/dev/null |
      while read -r alias; do [ -s "$ROOT/var/cache/zypp/solv/$alias/solv" ] || echo "$alias"; done)
    if [ -n "$uncached" ]; then
      printf '\n-- pending updates\n[not checked: no cached metadata for: %s]\n' "$(echo $uncached)"
    else
      run "package list age (old lists hide pending updates)" "stat -c '%y %n' $ROOT/var/cache/zypp/solv/*/solv"
      run "pending updates from cached metadata" "zypper --non-interactive --no-refresh list-updates"
      run "pending security patches from cached metadata" "zypper --non-interactive --no-refresh list-patches --category security"
    fi
    run "reboot required (exit 102 means yes)" "zypper --non-interactive needs-rebooting"
  elif [ "$manager" = pacman ]; then
    run "package list age (old lists hide pending updates)" "stat -c '%y %n' /var/lib/pacman/sync/*.db"
    run "pending updates from cached lists (exit 1 without output means none)" "pacman -Qu"
  elif [ "$manager" = apk ]; then
    list_age 'APKINDEX*' "$ROOT/var/cache/apk/" "$ROOT/etc/apk/cache/"
    run "pending updates from cached index" "apk --no-network version -l '<'"
  else
    printf '\n-- updates\n[not checked: unsupported package manager]\n'
  fi
  run "running kernel, then installed kernels from old to new" "uname -r; echo; ls -1 $ROOT/lib/modules | sort -V | tail -n 5"
}

section_bans() {
  root fail2ban-client "fail2ban jails" "fail2ban-client status"
  root fail2ban-client "fail2ban sshd jail" "fail2ban-client status sshd | grep -v 'Banned IP list'"
  root fail2ban-client "fail2ban sshd ban ports and action (compare with the sshd port)" "fail2ban-client -d 2>/dev/null | grep -F \"'sshd'\" | grep -oE \"'(port|actname)', '[^']*'\" | sort -u"
  need systemctl "ban services" "systemctl is-active fail2ban crowdsec crowdsec-firewall-bouncer sshguard"
}

# Read sshd log lines on stdin; print failure counts and the accepted logins.
# The prefix is anchored so that a crafted username cannot imitate a log entry.
SSH_LOG_SUMMARY='
  lines=$(grep -E "^[^]]*sshd(-session)?\[[0-9]+\]: (Accepted|Failed|Invalid user)")
  echo "failed authentication lines: $(printf "%s\n" "$lines" | grep -c "\]: Failed")"
  echo "invalid user lines (one attempt can also write a failed line): $(printf "%s\n" "$lines" | grep -c "\]: Invalid user")"
  echo "accepted logins (count, method, user, source):"
  printf "%s\n" "$lines" | sed -nE "s/^[^]]*\]: Accepted ([^ ]+) for ([^ ]+) from ([^ ]+).*/\1 \2 \3/p" | sort | uniq -c | sort -rn'

section_logins() {
  if [ "$(id -u)" -ne 0 ]; then
    printf '\n-- ssh logins\n[not checked: needs root]\n'
  else
    found=0
    if command -v journalctl >/dev/null 2>&1 && [ -n "$(journalctl -q -n 1 2>/dev/null)" ]; then
      found=1
      run "ssh logins in the journal, last 7d (nothing exists before the oldest entry)" "echo \"oldest entry: \$(journalctl -q -o short-iso 2>/dev/null | head -n 1 | cut -d ' ' -f 1)\"; journalctl -q --since -7d -t sshd -t sshd-session | { $SSH_LOG_SUMMARY; }"
    fi
    for log in "$ROOT/var/log/auth.log" "$ROOT/var/log/secure" "$ROOT/var/log/messages"; do
      grep -qsE 'sshd(-session)?\[' "$log" || continue
      found=1
      run "ssh logins in $log (whole file; rotated logs not read)" "echo \"oldest entry: \$(awk 'NR == 1 {print (\$1 ~ /^[0-9]+-/) ? \$1 : \$1 \" \" \$2 \" \" \$3; exit}' '$log')\"; { $SSH_LOG_SUMMARY; } < '$log'"
    done
    [ "$found" -eq 1 ] || printf '\n-- ssh logins\n[not checked: no journal or ssh log found]\n'
  fi
  need who "current sessions" "who"
}

section_services() {
  need systemctl "failed units" "systemctl --failed --no-legend --plain"
  need systemctl "running services" "systemctl list-units --type=service --state=running --no-legend --plain | awk '{print \$1}'"
}

# "journalctl -k" covers only the current boot, so match kernel messages instead.
OOM_KILLS='
  find_kills() { grep -iE "out of memory|oom-kill" | tail -n 5 | grep . || echo "none found in this source"; }
  oldest=$(journalctl -q -o short-iso _TRANSPORT=kernel 2>/dev/null | head -n 1 | cut -d " " -f 1)
  if [ -n "$oldest" ]; then
    echo "source: journal, last 7d; oldest kernel entry: $oldest"
    journalctl -q --since -7d _TRANSPORT=kernel | find_kills
  elif [ -n "$(dmesg 2>/dev/null | head -n 1)" ]; then
    echo "source: dmesg; current boot only, and old entries can be overwritten"
    dmesg | find_kills
  else
    echo "[not checked: no kernel log found]"
  fi'

section_resources() {
  run "disk space" "df -hP -x tmpfs -x devtmpfs -x overlay -x squashfs 2>/dev/null || df -hP"
  run "inodes" "df -iP -x tmpfs -x devtmpfs -x overlay -x squashfs 2>/dev/null || df -iP"
  need free "memory and swap (judge by available, not used)" "free -m"
  run "load and cores" "cat /proc/loadavg; nproc"
  root grep "out-of-memory kills" "$OOM_KILLS"
}

# Sort mounted folders into SEARCHED (local filesystems) and SKIPPED (other
# filesystems and EXCLUDED folders). Virtual filesystems that cannot hold programs
# are left out of both lists.
list_mounts() {
  SEARCHED=
  SKIPPED=
  for folder in $EXCLUDED; do
    [ ! -d "$folder" ] || SKIPPED="$SKIPPED$folder (excluded: package or container storage)
"
  done
  while read -r _ mount type _; do
    mount=$(printf '%b' "$mount")
    [ -d "$mount" ] || continue
    case $mount in "$ROOT"/proc/*|"$ROOT"/sys/*) continue ;; esac
    for folder in $EXCLUDED; do
      case $mount/ in "$folder"/*) continue 2 ;; esac
    done
    [ "$mount" != / ] || type=root
    case $type in
      root|ext2|ext3|ext4|xfs|btrfs|zfs|f2fs|jfs|reiserfs|bcachefs|tmpfs|ramfs)
        SEARCHED="$SEARCHED$mount
" ;;
      proc|sysfs|devtmpfs|devpts|cgroup|cgroup2|mqueue|hugetlbfs|debugfs|tracefs|securityfs|pstore|bpf|configfs|fusectl|binfmt_misc|autofs|nsfs|efivarfs|rpc_pipefs|selinuxfs) ;;
      *) SKIPPED="$SKIPPED$mount ($type)
" ;;
    esac
  done < "$ROOT/proc/mounts"
  export SEARCHED SKIPPED
}

section_files() {
  run "sensitive file modes" "stat -c '%a %U:%G %n' /etc/passwd /etc/shadow /etc/sudoers /etc/ssh/ssh_host_*_key"
  case $(package_manager) in
    apt) owner='dpkg -S' ;;
    dnf|yum|zypper) owner='rpm -qf' ;;
    pacman) owner='pacman -Qqo' ;;
    apk) owner='apk info --who-owns' ;;
    *) owner='' ;;
  esac
  label="setuid or setgid files not owned by a package"
  [ -n "$owner" ] || label="all setuid or setgid files [package ownership not checked: unsupported package manager]"
  list_mounts
  run "filesystems searched for setuid files" 'printf "%s" "$SEARCHED"'
  run "filesystems NOT searched for setuid files" 'printf "%s" "$SKIPPED"'
  LIMIT=120
  # Merged-/usr systems can register a file under its path without /usr.
  root find "$label" "owner='$owner'; "'set -- -path /proc -o -path /sys
  for folder in $EXCLUDED; do set -- "$@" -o -path "$folder"; done
  printf "%s" "$SEARCHED" | while read -r mount; do
    find "$mount" -xdev \( "$@" \) -prune -o -type f \( -perm -4000 -o -perm -2000 \) -print
  done | while read -r file; do
    if [ -n "$owner" ]; then
      $owner "$file" >/dev/null 2>&1 && continue
      [ "$file" != "${file#/usr}" ] && $owner "${file#/usr}" >/dev/null 2>&1 && continue
    fi
    ls -l "$file"
  done; true'
  LIMIT=40
  root find "world-writable system and service files (nested mounts not searched)" "find /etc /usr/local /opt /srv /var/www /root -xdev -type f -perm -0002 2>/dev/null; true"
  root find "secret-like files readable by every user (paths only; nested mounts not searched)" "find /home /opt /srv /var/www -xdev -maxdepth 6 -type f \\( -name '.env' -o -name '.env.*' -o -name '*.pem' -o -name '*.key' -o -name 'id_rsa' -o -name 'id_ed25519' \\) -perm -0004 -not -path '*/node_modules/*' 2>/dev/null; true"
}

section_kernel() {
  need sysctl "network and kernel settings" "sysctl net.ipv4.tcp_syncookies net.ipv4.ip_forward net.ipv4.conf.all.accept_redirects net.ipv4.conf.all.accept_source_route net.ipv4.conf.all.rp_filter kernel.randomize_va_space kernel.kptr_restrict fs.protected_symlinks fs.protected_hardlinks"
  need aa-status "AppArmor" "aa-status --enabled && echo enabled"
  need getenforce "SELinux" "getenforce"
}

section_jobs() {
  need systemctl "timers" "systemctl list-timers --all --no-legend --no-pager"
  run "cron files (names only; entries can hold secrets)" "cd $ROOT/ && ls -l etc/crontab etc/anacrontab etc/cron.d etc/cron.hourly etc/cron.daily etc/cron.weekly etc/cron.monthly var/spool/cron var/spool/cron/crontabs 2>/dev/null; true"
  need journalctl "log disk usage" "journalctl --disk-usage; ls -d /var/log/journal"
}

section_certs() {
  root openssl "Let's Encrypt certificate expiry" 'found=0; for cert in /etc/letsencrypt/live/*/cert.pem; do
    [ -f "$cert" ] || continue; found=1; echo "$cert $(openssl x509 -enddate -noout -in "$cert")"
  done; [ "$found" -eq 1 ] || echo "none found; other certificate stores are not inspected"'
}

main() {
  if [ "$(uname -s)" != Linux ]; then
    echo "collect.sh: supports Linux only" >&2
    exit 1
  fi
  if ! command -v timeout >/dev/null 2>&1; then
    echo "collect.sh: requires the timeout command" >&2
    exit 1
  fi
  [ "$#" -gt 0 ] || set -- $ALL
  for name in "$@"; do
    case " $ALL " in
      *" $name "*) ;;
      *) echo "collect.sh: unknown section '$name'; choose from: $ALL" >&2; exit 2 ;;
    esac
  done
  echo "collected=$(date -u +%Y-%m-%dT%H:%M:%SZ) host=$(uname -n) uid=$(id -u)"
  for name in "$@"; do
    printf '\n== %s\n' "$name"
    "section_$name"
  done
  printf '\n== end\n'
}

main "$@"
