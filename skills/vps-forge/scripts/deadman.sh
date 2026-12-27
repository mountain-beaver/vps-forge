#!/usr/bin/env bash
# vps-forge deadman: automatic rollback of SSH / firewall / sudo / PAM config and authorized_keys
# unless disarmed.
#
#   vps-forge-deadman arm [MINUTES] [--ip ADDR]
#                                     snapshot config now, roll back in MINUTES (default 5). The
#                                     rollback also unbans ADDR in fail2ban (default: the SSH
#                                     client address of this session)
#   vps-forge-deadman extend MINUTES  still armed and need more time before the test: move the
#                                     rollback to MINUTES from now. Same snapshot; never use it to
#                                     keep a change whose test login failed
#   vps-forge-deadman run [--minutes N] [--ip ADDR] [--stdin-size BYTES] -- COMMAND [ARG...]
#                                     arm (unless already armed) and run COMMAND under the timer, in
#                                     its own systemd service: it survives a dropped SSH session, and
#                                     a rollback stops it and its children before restoring files.
#                                     Exits with COMMAND's status, or 3 if a rollback ran meanwhile.
#                                     Never disarms. Processes COMMAND leaves behind are stopped.
#                                     --stdin-size: start only if stdin has exactly BYTES bytes, so
#                                     a script cut off on its way here is never run
#   vps-forge-deadman disarm          the change works: cancel the rollback. Exits 3 (and prints
#                                     ROLLED BACK) if a rollback already ran since arm: then the
#                                     changes were NOT kept
#   vps-forge-deadman status          show timer and snapshots
#   vps-forge-deadman restore [DIR]   roll back now (to DIR, else the armed snapshot, else the latest)
#   vps-forge-deadman snapshot        take a snapshot without arming
#   vps-forge-deadman client-ip       print the address of this session's SSH client (works under
#                                     sudo); exits 1 outside an SSH session
#
# Typical use around a risky change:
#   vps-forge-deadman arm 5 → change sshd/ufw → test from a NEW connection → vps-forge-deadman disarm
#   vps-forge-deadman run -- ufw enable → test from a NEW connection → vps-forge-deadman disarm
# The test must bypass SSH multiplexing, or it reuses the old connection and proves nothing:
#   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
# (NOPASSWD sudo; for password sudo see references/ssh.md "Test and disarm")
# If the new connection fails, do nothing: the timer restores the snapshot, reloads ssh and
# restores the previous ufw state. Existing SSH sessions survive (ssh.service uses KillMode=process).
# The timer is runtime-only, so arm also enables vps-forge-deadman-boot.service: if the server
# reboots while armed, the rollback runs at boot instead.
#
# Install once (must be a file on disk, not piped):
#   install -m 755 deadman.sh /usr/local/sbin/vps-forge-deadman
# Part of vps-forge (MIT).

set -uo pipefail
# ufw status is translated on localized systems ("Status: aktiv"); the checks below
# grep for the English "Status: active".
export LC_ALL=C
umask 077

ROOT=${VPS_FORGE_ROOT:-/}          # test hook: operate on a fake root
SKIP_SERVICES=${VPS_FORGE_SKIP_SERVICES:-0}
STATE="${ROOT%/}/var/lib/vps-forge/deadman"
UNIT=vps-forge-deadman
BOOT_UNIT=vps-forge-deadman-boot.service
RUN_UNIT=vps-forge-deadman-run.service   # the command started by `run`
RUN_DIR=/run/vps-forge-deadman           # its arguments and stdin, only while it starts
RESTORE_UNIT=vps-forge-deadman-restore.service   # a manual `restore`
BOOT_FILE="${ROOT%/}/etc/systemd/system/$BOOT_UNIT"
BOOT_LINK="${ROOT%/}/etc/systemd/system/multi-user.target.wants/$BOOT_UNIT"
KEEP=10
# A path absent at snapshot time is removed (moved aside) by the rollback if it appeared since.
PATHS=(etc/ssh etc/default/ssh etc/ufw etc/default/ufw etc/nftables.conf etc/iptables
       etc/sudoers etc/sudoers.d etc/pam.d/sshd etc/pam.d/sudo etc/pam.d/common-auth
       etc/pam.d/common-account etc/pam.d/common-password etc/pam.d/common-session
       etc/pam.d/common-session-noninteractive etc/security/access.conf
       etc/systemd/system/ssh.socket etc/systemd/system/ssh.service
       etc/systemd/system/ssh.socket.d etc/systemd/system/ssh.service.d)
# Also snapshotted: the authorized_keys of root and of every account with a login shell (key_paths).
# Their `systemctl is-enabled` state is recorded at snapshot time and re-applied by the rollback.
UNITS=(ssh.service ssh.socket ufw.service nftables.service netfilter-persistent.service)

log() { echo "deadman: $*"; command -v logger >/dev/null 2>&1 && logger -t vps-forge-deadman -- "$*"; return 0; }
die() { echo "deadman: ERROR: $*" >&2; exit 1; }
usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "${BASH_SOURCE[0]}" 2>/dev/null; }

need_root() { [[ ${EUID:-$(id -u)} -eq 0 ]] || die "run as root"; }
is_armed() { # timer exists and has not fired yet (test mode: the armed-at marker exists)
  if [[ "$SKIP_SERVICES" == 1 ]]; then [[ -f "$STATE/armed-at" ]] && ! rolled_back_since_arm; return; fi
  [[ "$(systemctl show -p SubState --value "$UNIT.timer" 2>/dev/null)" == "waiting" ]]
}
# $STATE/armed-at is written by arm (which first deletes restored-at) and removed by a successful
# disarm. $STATE/restored-at is written by every restore before it touches a file. Both present =
# a rollback ran in this session. No timestamp comparison: a boot-time restore may run with the
# clock still wrong (before NTP sync).
rolled_back_since_arm() { [[ -f "$STATE/armed-at" && -f "$STATE/restored-at" ]]; }
restore_running() { # the timer's, the boot unit's or a manual rollback
  [[ "$SKIP_SERVICES" == 1 ]] && return 1
  local u
  for u in "$UNIT.service" "$BOOT_UNIT" "$RESTORE_UNIT"; do
    [[ "$(systemctl show -p ActiveState --value "$u" 2>/dev/null)" =~ ^(activating|active|deactivating)$ ]] && return 0
  done
  return 1
}
run_procs() { # pids in the unit's cgroup (v2, or systemd's own v1 hierarchy)
  cat "/sys/fs/cgroup/system.slice/$RUN_UNIT/cgroup.procs" \
      "/sys/fs/cgroup/systemd/system.slice/$RUN_UNIT/cgroup.procs" 2>/dev/null
}
# A command started by `run` is still going, or systemd can't tell. Not knowing counts as yes:
# reading it as "stopped" would let a rollback or a disarm race with a live command.
run_active() {
  local st
  [[ "$SKIP_SERVICES" == 1 ]] && return 1
  [[ -n "$(run_procs)" ]] && return 0
  st=$(systemctl show -p ActiveState --value "$RUN_UNIT" 2>/dev/null) || return 0
  [[ "$st" != inactive && "$st" != failed ]]
}
# From inside `run` these would wait for, or kill, the command they are part of.
not_inside_run() { # subcommand
  if [[ -n "${VPS_FORGE_IN_RUN:-}" ]] || grep -qsF "/$RUN_UNIT" /proc/self/cgroup; then
    die "'$1' can't be used inside 'vps-forge-deadman run'"
  fi
}
# TERM, 5 seconds, KILL (the unit's TimeoutStopSec), for every process in the unit's cgroup:
# a command that keeps rewriting the config must not outlive the rollback.
stop_run() {
  run_active || return 0
  log "stopping the command started by 'run'"
  timeout 20 systemctl stop "$RUN_UNIT" 2>/dev/null
  if [[ -n "$(run_procs)" ]]; then
    systemctl kill -s KILL "$RUN_UNIT" 2>/dev/null
    # shellcheck disable=SC2046  # one pid per word
    kill -KILL $(run_procs) 2>/dev/null
    sleep 1
  fi
  ! run_active
}
# A previous arm whose rollback has not run yet: the server rebooted while armed, and the boot
# unit is queued or waiting for its After= units. A new arm now would snapshot the broken state.
boot_restore_pending() {
  [[ -e "$STATE/armed" ]] && return 0
  [[ "$SKIP_SERVICES" == 1 ]] && return 1
  [[ -n "$(systemctl list-jobs --no-legend "$BOOT_UNIT" 2>/dev/null)" ]]
}
# One command at a time: arm, disarm, snapshot and restore hold $STATE/lock (fd 9) until exit.
lock() { # seconds to wait
  mkdir -p "$STATE" && exec 9>"$STATE/lock" || return 1
  flock -w "$1" 9
}
report_running() {
  echo "deadman: ROLLBACK IN PROGRESS. Your changes are being reverted; check 'vps-forge-deadman status' in a minute." >&2
}
report_rollback() {
  local when
  when=$(cat "$STATE/last-restore" 2>/dev/null) || when=$(date -u -d "@$(cat "$STATE/restored-at")" +%FT%TZ 2>/dev/null)
  echo "deadman: ROLLED BACK at ${when:-unknown time}: the config was restored from the snapshot taken at arm." >&2
  if [[ -s "$STATE/restore-partial" ]]; then
    echo "deadman: ROLLBACK $(cat "$STATE/restore-partial"). Fix these by hand from the snapshot." >&2
  fi
  echo "deadman: Your changes were NOT kept. Find out why the new connection failed, then arm again and redo the change." >&2
}

# The systemd-run timer is transient and lost on reboot. This persistent unit runs the same
# restore at boot while $STATE/armed exists; disarm and restore remove the marker and the unit.
install_boot_unit() { # snapshot-dir
  local dir=$1
  mkdir -p "$(dirname "$BOOT_LINK")" || return 1
  # Never order this unit Before=ssh.service: restore runs a blocking 'systemctl restart ssh'.
  cat > "$BOOT_FILE.tmp" <<UNIT_EOF || return 1
[Unit]
Description=vps-forge deadman: roll back a change that was still armed at reboot
ConditionPathExists=$STATE/armed
After=local-fs.target network.target ssh.service ssh.socket ufw.service nftables.service fail2ban.service

[Service]
Type=oneshot
# longer than the 5 minutes that 'restore --armed' may wait for the lock
TimeoutStartSec=15min
ExecStart=/bin/bash $STATE/bin/deadman.sh restore --armed $dir

[Install]
WantedBy=multi-user.target
UNIT_EOF
  chmod 644 "$BOOT_FILE.tmp" && mv -f "$BOOT_FILE.tmp" "$BOOT_FILE" || return 1
  ln -sfn "/etc/systemd/system/$BOOT_UNIT" "$BOOT_LINK" || return 1
  [[ "$SKIP_SERVICES" == 1 ]] || systemctl daemon-reload
}
# Also ends the arm: $STATE/armed-snapshot is what the timer and the boot unit check before
# they roll back, so a stale one (from an older arm) never acts on the current state.
remove_boot_unit() { rm -f "$STATE/armed" "$STATE/armed-snapshot" "$BOOT_LINK" "$BOOT_FILE" "$BOOT_FILE.tmp"; }

valid_ip() { # an IPv4 or IPv6 literal
  local ip=${1:-} o
  if [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]]; then
    for o in "${BASH_REMATCH[@]:1}"; do ((10#$o <= 255)) || return 1; done
    return 0
  fi
  [[ ${#ip} -le 45 && "$ip" == *:*:* && "$ip" =~ ^[0-9A-Fa-f:]+(:[0-9]{1,3}(\.[0-9]{1,3}){3})?$ ]] || return 1
  [[ ! "$ip" =~ [0-9A-Fa-f]{5} && "$ip" != *:::* && "${ip#*::}" != *::* ]]
}
client_ip() { # address of the SSH client that runs this; sudo drops SSH_CLIENT, so walk up the parents
  local v=${SSH_CLIENT:-${SSH_CONNECTION:-}} pid=$$ i
  for ((i = 0; i < 16 && ${#v} == 0; i++)); do
    pid=$(awk '/^PPid:/ {print $2}' "/proc/$pid/status" 2>/dev/null)
    [[ "$pid" =~ ^[0-9]+$ ]] && (( pid > 1 )) || break
    v=$(tr '\0' '\n' 2>/dev/null < "/proc/$pid/environ" | sed -n 's/^SSH_CLIENT=//p; s/^SSH_CONNECTION=//p' | head -n 1)
  done
  v=${v%% *}
  valid_ip "$v" && echo "$v"
}
recorded_ip() { # snapshot-dir -> the validated address saved at arm, or nothing
  local ip=""
  [[ -f "$1/unban-ip" ]] && read -r ip < "$1/unban-ip"
  valid_ip "$ip" && echo "$ip"
}
# Verification logins can trip fail2ban; a rollback that leaves the user banned doesn't help.
# Runs last in restore: a fail2ban restart re-applies bans from its database.
unban_client() { # snapshot-dir
  local ip i
  command -v fail2ban-client >/dev/null 2>&1 || return 0
  systemctl is-active --quiet fail2ban 2>/dev/null || return 0
  ip=$(recorded_ip "$1")
  if [[ -z "$ip" ]]; then
    log "NOTE: no client IP was recorded at arm. If fail2ban banned you, run from the console: fail2ban-client unban <your-ip>"
    return 0
  fi
  for ((i = 0; i < 10; i++)); do timeout 5 fail2ban-client ping >/dev/null 2>&1 && break; sleep 1; done
  if timeout 20 fail2ban-client unban "$ip" >/dev/null 2>&1; then
    log "fail2ban: unbanned $ip in all jails"
  else
    log "WARNING: 'fail2ban-client unban $ip' failed; run it from the console"
    return 1
  fi
}

# A home-relative path is only touched when its directory is real: no symlink anywhere on the way,
# so a user who points ~/.ssh elsewhere can't make the root-run rollback write outside the home.
safe_parent() { # relative path
  local base d
  base=$(readlink -f "$ROOT") || return 1
  d="${base%/}/$(dirname "$1")"
  [[ -d "$d" && ! -L "$d" && "$(readlink -f "$d")" == "$d" ]]
}
# Who controls a path: uid:gid of the one account that owns directories on the way, 0:0 when root
# owns them all and none is group- or world-writable, -1 (leave the path alone) when a directory
# can't be read, two accounts share the way, or a root directory is writable by others. A user can
# swap a directory they control for a symlink at any moment, even after safe_parent said yes, so
# such paths are read and written only with that user's rights (as_owner): the race then gets
# them nothing they couldn't do anyway.
path_owner() { # relative path
  local d s owner=0:0
  d="${ROOT%/}/$(dirname "$1")"
  while [[ -n "$d" && "$d" != / && "$d" != "${ROOT%/}" ]]; do
    s=$(stat -c '%u:%g %a' -- "$d" 2>/dev/null) || { echo -1; return; }
    if [[ "$s" == 0:* ]]; then
      (( 8#${s#* } & 8#022 )) && { echo -1; return; }
    elif [[ "$owner" == 0:0 ]]; then owner=${s% *}
    elif [[ "${owner%%:*}" != "${s%%:*}" ]]; then echo -1; return
    fi
    d=$(dirname "$d")
  done
  echo "$owner"
}
# Reads a user's file for root: regular files only, at most 1 MiB, 10 seconds (no /dev/zero, no FIFO).
read_owned() { # owner path out-file
  as_owner "$1" test -f "$2" || return 1
  as_owner "$1" timeout 10 head -c 1048577 -- "$2" > "$3" || return 1
  (( $(stat -c %s -- "$3") <= 1048576 )) || { : > "$3"; return 1; }
}
as_owner() { # uid:gid command...
  local o=$1; shift
  if [[ "${o%%:*}" == "$(id -u)" ]]; then "$@"
  else setpriv --reuid="${o%%:*}" --regid="${o#*:}" --clear-groups -- "$@"; fi
}
# The skill edits these (the admin's key, emptying root's file), and a wrong edit locks the user out.
key_paths() {
  local home seen=" "
  { echo /root; awk -F: '$7 !~ /(nologin|false|sync|halt|shutdown)$/ {print $6}' "${ROOT%/}/etc/passwd" 2>/dev/null; } |
  while IFS= read -r home; do
    home=${home%/}
    [[ "$home" == /?* && "$home" != *..* && "$seen" != *" $home "* ]] || continue
    seen+="$home "
    safe_parent "${home#/}/.ssh/authorized_keys" && echo "${home#/}/.ssh/authorized_keys"
  done
}

snapshot() { # -> prints snapshot dir
  local ts dir p u o m stage existing=() owned=() absent=() keep all=()
  ts=$(date +%Y%m%d-%H%M%S)
  # unique even within one second: a second snapshot must never overwrite the armed one
  mkdir -p "$STATE" && dir=$(mktemp -d "$STATE/$ts-XXXX") || die "cannot create a snapshot dir in $STATE"
  all=("${PATHS[@]}")
  while IFS= read -r p; do [[ -n "$p" ]] && all+=("$p"); done < <(key_paths)
  for p in "${all[@]}"; do
    o=0:0; [[ "$p" == etc/* ]] || o=$(path_owner "$p")
    if [[ "$o" == -1 ]]; then log "WARNING: cannot inspect /$(dirname "$p"); /$p is not in the snapshot"
    elif [[ "$o" != 0:* ]]; then
      if as_owner "$o" test -e "${ROOT%/}/$p" -o -L "${ROOT%/}/$p"; then owned+=("$p")
      elif [[ -e "${ROOT%/}/$p" || -L "${ROOT%/}/$p" ]]; then log "WARNING: /$p exists but its owner can't reach it; it is not in the snapshot"
      else absent+=("$p"); fi
    elif [[ -e "${ROOT%/}/$p" || -L "${ROOT%/}/$p" ]]; then existing+=("$p"); else absent+=("$p"); fi
  done
  ((${#existing[@]})) || die "nothing to snapshot"
  tar -C "$ROOT" -cpf "$dir/snapshot.tar" "${existing[@]}" || die "tar failed"
  # Files in a home root doesn't control: copied with the owner's rights, never followed as root.
  if ((${#owned[@]})); then
    stage=$(mktemp -d) || die "mktemp failed"
    for p in "${owned[@]}"; do
      o=$(path_owner "$p")
      mkdir -p "$stage/$(dirname "$p")"
      if [[ "$o" != -1 && "$o" != 0:* ]] && read_owned "$o" "${ROOT%/}/$p" "$stage/$p" \
         && m=$(as_owner "$o" stat -L -c %a -- "${ROOT%/}/$p"); then
        chmod "$m" "$stage/$p"; chown "$o" "$stage/$p" 2>/dev/null || true
        tar -C "$stage" -rpf "$dir/snapshot.tar" "$p" || die "tar failed"
        existing+=("$p")
      else
        log "WARNING: cannot read /$p as its owner (not a regular file, over 1 MiB, or unreadable); it is not in the snapshot"
      fi
    done
    rm -rf "$stage"
  fi
  printf '%s\n' "${existing[@]}" > "$dir/paths"
  printf '%s\n' "${absent[@]}" > "$dir/absent"
  if [[ "$SKIP_SERVICES" != 1 ]]; then
    for u in "${UNITS[@]}"; do echo "$u $(systemctl is-enabled "$u" 2>/dev/null | head -n 1)"; done > "$dir/units"
    # tables present now; a rollback deletes only newer ones that the rolled-back config declares
    command -v nft >/dev/null 2>&1 && { nft list tables > "$dir/nft-tables" 2>/dev/null || rm -f "$dir/nft-tables"; save_nft_tables "$dir"; }
    for u in iptables ip6tables; do
      command -v "$u" >/dev/null 2>&1 || continue
      base_chains "$u" > "$dir/$u" || rm -f "$dir/$u"
    done
  fi
  {
    local ufw_active=0 ssh_socket=0 nft_active=0 docker_rules=0
    if [[ "$SKIP_SERVICES" != 1 ]]; then
      [[ "$(ufw_state)" == active ]] && ufw_active=1
      systemctl is-enabled --quiet ssh.socket 2>/dev/null && ssh_socket=1
      systemctl is-active --quiet nftables 2>/dev/null && nft_active=1
      docker_rules_present && docker_rules=1 && docker_dnat > "$dir/docker-dnat"
    fi
    echo "docker_rules=$docker_rules"
    echo "ufw_active=$ufw_active"; echo "ssh_socket=$ssh_socket"; echo "nft_active=$nft_active"
    echo "created=$(date -u +%FT%TZ)"
  } > "$dir/meta"
  ln -sfn "$dir" "$STATE/latest"
  # keep the newest $KEEP snapshots, and never the armed one or the target of latest
  keep=" $(basename "$(readlink -f "$STATE/latest")") $(basename "$(cat "$STATE/armed-snapshot" 2>/dev/null)") $(basename "$(cat "$STATE/armed" 2>/dev/null)") "
  find "$STATE" -mindepth 1 -maxdepth 1 -type d -name '20*' -printf '%f\n' | sort | head -n -"$KEEP" \
    | while read -r old; do [[ "$keep" == *" $old "* ]] || rm -rf "${STATE:?}/$old"; done
  echo "$dir"
}

restore_owned() { # rel-path owner tmpdir rbdir: put a home file back with its owner's rights
  local p=$1 o=$2 src="$3/$1" dst="${ROOT%/}/$1" bak="$4/$1" mode
  # An old-format snapshot may hold a symlink; reading through it as root could leak its target.
  [[ -f "$src" && ! -L "$src" ]] || { log "ERROR: the snapshot of /$p is not a regular file"; return 1; }
  mode=$(stat -c %a -- "$src")
  mkdir -p "$(dirname "$bak")"
  if as_owner "$o" test -e "$dst"; then
    read_owned "$o" "$dst" "$bak" 2>/dev/null || log "WARNING: the current /$p could not be kept (not a regular file or over 1 MiB)"
    chmod 600 "$bak" 2>/dev/null
  fi
  # shellcheck disable=SC2016  # expanded by the inner shell
  as_owner "$o" sh -c 'umask 077; n="$1.vps-forge-new"; rm -f -- "$n" && cat > "$n" && chmod "$2" "$n" && mv -fT -- "$n" "$1"' \
    sh "$dst" "$mode" < "$src" || { log "ERROR: cannot write /$p as its owner; it was NOT restored"; return 1; }
}

swap_in() { # src dst bak: replace dst with src; the replaced version is moved to bak
  local src=$1 dst=$2 bak=$3 new="$2.vps-forge-new" moved=0
  rm -rf "$new"
  cp -a "$src" "$new" || { log "ERROR: copy failed for $dst"; rm -rf "$new"; return 1; }
  if [[ -e "$dst" || -L "$dst" ]]; then
    # If the current version can't be moved aside, a plain mv below would drop the snapshot
    # copy INSIDE the old directory and leave the old config in force.
    if ! { mkdir -p "$(dirname "$bak")" && rm -rf "$bak" && mv -T "$dst" "$bak"; }; then
      log "ERROR: cannot move $dst aside to $bak; $dst was NOT restored"
      rm -rf "$new"
      return 1
    fi
    moved=1
  fi
  if ! mv -T "$new" "$dst"; then
    # Put the moved-aside version back rather than leave the path missing.
    if ((moved)) && mv -T "$bak" "$dst"; then
      log "ERROR: cannot move the snapshot copy into $dst; the current version was put back, $dst was NOT restored"
    elif ((moved)); then
      log "ERROR: cannot move the snapshot copy into $dst and $dst is now MISSING: move $new (or $bak) to $dst by hand"
    else
      log "ERROR: cannot move the snapshot copy $new into $dst"
    fi
    return 1
  fi
}

# Re-apply the enable state recorded at snapshot time. Runs after the files are restored and
# systemd reloaded: a restored file can itself add or remove a mask symlink. What counts is the
# state read back afterwards, not the exit status of a step.
restore_unit_states() { # snapshot-dir
  local u was now new rc=0
  [[ -f "$1/units" ]] || return 0
  while read -r u was; do
    case "$was" in enabled|disabled|masked) ;; *) continue ;; esac
    now=$(systemctl is-enabled "$u" 2>/dev/null); now=${now%%$'\n'*}
    [[ -z "$now" || "$now" == not-found || "$now" == "$was" ]] && continue
    if [[ "$was" == masked ]]; then systemctl mask "$u"
    else
      [[ "$now" != masked* ]] || { systemctl unmask "$u"; systemctl unmask --runtime "$u"; }
      if [[ "$was" == enabled ]]; then systemctl enable "$u"
      else systemctl disable "$u"; [[ "$now" != *-runtime ]] || systemctl disable --runtime "$u"; fi
    fi >/dev/null 2>&1
    new=$(systemctl is-enabled "$u" 2>/dev/null); new=${new%%$'\n'*}
    if [[ "$new" == "$was" ]] || [[ "$was" == disabled && -n "$new" && "$new" != enabled* && "$new" != masked* ]]; then
      log "$u: $now -> $was (as at snapshot time)"
    else
      log "WARNING: could not set $u back to $was (it is ${new:-unknown})"; rc=1
    fi
  done < "$1/units"
  return "$rc"
}

# Never `command | grep -q` in this script: grep leaves at the first match, the writer then dies of
# SIGPIPE, and pipefail turns "found" into "not found" now and then. Capture first.
ufw_state() { # active, inactive, unknown, or nothing when ufw is not installed
  local out
  command -v ufw >/dev/null 2>&1 || return 0
  out=$'\n'$(ufw status 2>/dev/null)
  case "$out" in *$'\nStatus: active'*) echo active ;; *$'\nStatus: inactive'*) echo inactive ;; *) echo unknown ;; esac
}

# "family name" for every table that nftables configs declare. nft itself is the parser: each config
# is loaded into an empty network namespace, so includes, defines and any layout count. Only a
# config that can't be loaded there (broken, or namespaces are forbidden) is searched as text; what
# that misses is caught by restore_nft_tables and unknown_nft_tables.
nft_declared_tables() { # files...
  local f t out
  for f in "$@"; do
    [[ "$f" == *nftables.conf && -f "$f" ]] || continue
    # shellcheck disable=SC2016,SC2046  # expanded by the inner shell; one interface per word
    if out=$(cd /etc && timeout 20 unshare -n sh -c 'f=$1; shift
      for i; do ip link add "$i" type dummy; done   # "iif eth0" needs an interface of that name
      nft -f "$f" && nft list tables' sh "$f" $(ls /sys/class/net) 2>/dev/null); then
      sed -n 's/^table //p' <<<"$out"
      continue
    fi
    while read -r t; do
      set -- $t
      case "${1:-}" in ip|ip6|inet|arp|bridge|netdev) [[ -n "${2:-}" ]] && echo "$1 $2" ;; ?*) echo "ip $1" ;; esac
    done < <(sed -E 's/"[^"]*"//g; s/#.*//' "$f" | grep -oE '(^|[;{}[:space:]])table[[:space:]]+[A-Za-z0-9_-]+([[:space:]]+[A-Za-z0-9_-]+)?' \
      | sed -E 's/^.*table[[:space:]]+//')
  done | sort -u
}
# Never "delete every table added since arm": ufw (iptables-nft), fail2ban and docker add theirs
# at runtime. Delete only a table that did not exist at arm AND is declared in config that this
# rollback removed or replaced (a table loaded from the rolled-back /etc/nftables.conf).
drop_new_nft_tables() { # snapshot-dir rolled-back-dir changed-paths...
  local dir=$1 rb=$2 p fam name declared files=()
  shift 2
  [[ -f "$dir/nft-tables" ]] && command -v nft >/dev/null 2>&1 || return 0
  for p in "$@"; do [[ -e "$rb/$p" ]] && files+=("$rb/$p"); done
  ((${#files[@]})) || return 0
  declared=$(nft_declared_tables "${files[@]}")
  [[ -n "$declared" ]] || return 0
  while read -r _ fam name; do
    [[ -n "$name" ]] && ! grep -qxF "table $fam $name" "$dir/nft-tables" && grep -qxF "$fam $name" <<<"$declared" || continue
    if nft delete table "$fam" "$name"; then log "nftables: deleted table $fam $name (loaded after the snapshot from the rolled-back config)"
    else log "WARNING: could not delete nftables table $fam $name"; fi
  done < <(nft list tables 2>/dev/null)
}

# Load the restored /etc/nftables.conf so that it REPLACES what is loaded: every table that it or
# the rolled-back config declares is deleted in the same transaction. A plain `nft -f` of a config
# without "flush ruleset" only appends, and a drop rule added during the window would stay first.
# With Docker or ufw active, "flush ruleset" is left out, because it wipes their tables too; what a
# shared table or an included file still wipes comes back with the ufw reload and restore_docker_rules.
reload_nftables() { # rolled-back-dir keep-others(0|1)
  local conf=/etc/nftables.conf script fam name rc
  nft -c -f "$conf" || return 1
  script=$(mktemp) || return 1
  while read -r fam name; do
    printf 'table %s %s {}\ndelete table %s %s\n' "$fam" "$name" "$fam" "$name"
  done < <(nft_declared_tables "$conf" "$1/etc/nftables.conf") > "$script"
  if [[ "$2" == 1 ]]; then sed -E 's/(^|[;[:space:]])flush[[:space:]]+ruleset[[:space:]]*(;|$)/\1/' "$conf"
  else cat "$conf"; fi >> "$script"
  (cd /etc && nft -f "$script"); rc=$?
  rm -f "$script"
  return "$rc"
}
# "family name" of every loaded table that can drop incoming packets, except those that services
# rewrite at runtime and those of iptables-nft (restore_base_chains handles INPUT and OUTPUT there).
nft_blocking_tables() {
  local fam name list
  while read -r _ fam name; do
    [[ -n "$name" && ! "$name" =~ ^(f2b|fail2ban|crowdsec|docker|firewalld|libvirt|netavark|podman|tailscale|sshguard|wg-quick|incus|lxd|kube|cali|cilium) ]] || continue
    list=$(nft list table "$fam" "$name" 2>/dev/null) || continue
    if [[ "$fam $name" =~ ^ip(6?)\ (filter|nat|mangle|raw|security)$ ]] && base_chains "ip${BASH_REMATCH[1]}tables" >/dev/null; then
      list=$(awk '$1 == "chain" {c = $2} c != "INPUT" && c != "PREROUTING"' <<<"$list")
    fi
    grep -qE 'hook (input|prerouting|ingress) ' <<<"$list" && echo "$fam $name"
  done < <(nft list tables 2>/dev/null)
}
save_nft_tables() { # snapshot-dir: one file per table, first line "# family name"
  local fam name n=0
  mkdir -p "$1/nft-own" || return 1
  while read -r fam name; do
    n=$((n + 1))
    { echo "# $fam $name"; nft -s list table "$fam" "$name"; } > "$1/nft-own/$n" 2>/dev/null || rm -f "$1/nft-own/$n"
  done < <(nft_blocking_tables)
}
nft_rules() { # listing -> without comments and set elements, which change at runtime
  awk '/^#/ {next} /elements = \{/ {skip = 1} skip {if (/\}/) skip = 0; next} 1'
}
# The proof that the tables which decide about incoming packets are as they were at arm, whatever
# the config files say: a table that differs is replaced by its saved copy, then compared again.
restore_nft_tables() { # snapshot-dir -> names of the tables that still differ
  local f fam name was
  for f in "$1"/nft-own/*; do
    [[ -f "$f" ]] || continue
    read -r _ fam name < "$f"
    was=$(nft_rules < "$f")
    [[ "$(nft -s list table "$fam" "$name" 2>/dev/null | nft_rules)" == "$was" ]] && continue
    { printf 'table %s %s {}\ndelete table %s %s\n' "$fam" "$name" "$fam" "$name"; cat "$f"; } | nft -f - 2>/dev/null
    if [[ "$(nft -s list table "$fam" "$name" 2>/dev/null | nft_rules)" == "$was" ]]; then
      log "nftables: table $fam $name is as at snapshot time again" >&2
    else echo "$fam $name"; fi
  done
}
# A blocking table that appeared after arm and that no config declares: made by hand
# (`nft add table ...`), or by a service. Deleting a service's table would open the server, so it
# is only named.
unknown_nft_tables() { # snapshot-dir
  local t
  [[ -f "$1/nft-tables" ]] && command -v nft >/dev/null 2>&1 || return 0
  while read -r t; do grep -qxF "table $t" "$1/nft-tables" || echo "$t"; done < <(nft_blocking_tables)
}

base_chains() { # iptables|ip6tables -> policy and rules of INPUT and OUTPUT
  "$1" -w 10 -S INPUT 2>/dev/null && "$1" -w 10 -S OUTPUT 2>/dev/null
}
base_chains_input() { # saved current -> input for iptables-restore --noflush
  echo '*filter'
  sed -nE 's/^-P (INPUT|OUTPUT) (ACCEPT|DROP)$/:\1 \2 [0:0]/p' <<<"$1"
  printf '%s\n' '-F INPUT' '-F OUTPUT'
  grep -E -- '^-A .*-j f2b-' <<<"$2"
  grep '^-A ' <<<"$1"
  echo COMMIT
}
# `iptables -P INPUT DROP` or `iptables -I INPUT ...` changes no file, so restoring files can't
# undo it. Put the policy and rules of INPUT and OUTPUT back as they were at arm. Jumps to
# fail2ban's chains are kept as they are now: fail2ban adds and removes those at runtime.
restore_base_chains() { # snapshot-dir
  local ipt was now t line rc=0
  for ipt in iptables ip6tables; do
    [[ -s "$1/$ipt" ]] && command -v "$ipt" >/dev/null 2>&1 || continue
    was=$(grep -vE -- '-j f2b-' "$1/$ipt")
    now=$(base_chains "$ipt") || { rc=1; continue; }
    [[ "$was" == "$(grep -vE -- '-j f2b-' <<<"$now")" ]] && continue
    if base_chains_input "$was" "$now" | "$ipt-restore" -w 10 --noflush; then
      log "$ipt: INPUT and OUTPUT are as at snapshot time again"
      continue
    fi
    # One rule that can't be loaded rejects the whole set, policy included. Typical: the chain it
    # jumps to left with its service. Put back every rule that still works.
    was=$(while IFS= read -r line; do
      t=$(sed -nE 's/.* -[jg] ([^ ]+).*/\1/p' <<<"$line")
      [[ -z "$t" || "$t" =~ ^(ACCEPT|DROP|REJECT|RETURN|LOG|NFLOG|NFQUEUE|MARK|CONNMARK|SECMARK|CONNSECMARK|CT|NOTRACK|AUDIT|CLASSIFY|DSCP|TOS|TTL|HL|TCPMSS|TCPOPTSTRIP|SET|SYNPROXY|TARPIT|TEE|TRACE|HMARK|IDLETIMER|LED|RATEEST)$ ]] || "$ipt" -w 10 -S "$t" >/dev/null 2>&1 || continue
      printf '%s\n' "$line"
    done <<<"$was")
    rc=1
    if base_chains_input "$was" "$now" | "$ipt-restore" -w 10 --noflush; then
      log "WARNING: $ipt: INPUT and OUTPUT are back, without the rules whose target chain no longer exists"
    else
      log "WARNING: could not put the $ipt INPUT and OUTPUT chains back"
      for t in INPUT OUTPUT; do grep -qx -- "-P $t ACCEPT" <<<"$was" && "$ipt" -w 10 -P "$t" ACCEPT; done
    fi
  done
  return "$rc"
}

docker_dnat() { # "tcp 8080" for every port that Docker's rules forward (IPv4)
  local nat
  nat=$(iptables -w 10 -t nat -S DOCKER 2>/dev/null) || return 0
  sed -nE 's/^-A DOCKER .*-p ([a-z]+) .*--dport ([0-9]+) .*-j DNAT.*/\1 \2/p' <<<"$nat" | sort -u
}
docker_published() { # the same list as Docker's API gives it; fails when the API can't be asked
  local ports
  ports=$(timeout 20 docker ps --format '{{.Ports}}' 2>/dev/null) || return 1
  tr ',' '\n' <<<"$ports" | sed -nE 's/^ *[0-9.]+:([0-9]+)(-([0-9]+))?->[^/]*\/([a-z]+).*/\4 \1 \3/p' \
    | awk '{for (p = $2; p <= ($3 ? $3 : $2); p++) print $1, p}' | sort -u
}
docker_rules_present() { # [snapshot-dir]: the chains, the jumps to them, DNAT for every published port
  local nat fwd tables want
  if ! nat=$(iptables -w 10 -t nat -S 2>/dev/null) || ! grep -q '^-N DOCKER$' <<<"$nat"; then
    tables=$(nft list tables 2>/dev/null); grep -q ' docker-bridges$' <<<"$tables"; return
  fi
  grep -q '^-A PREROUTING .*-j DOCKER$' <<<"$nat" && iptables -w 10 -S DOCKER >/dev/null 2>&1 \
    && fwd=$(iptables -w 10 -S FORWARD 2>/dev/null) && grep -q -- '-j DOCKER' <<<"$fwd" || return 1
  # Expected: what had a rule at arm and is still published. Without Docker's client (a separate
  # package on Debian 13) the list from arm has to do.
  if want=$(docker_published); then
    [[ ! -f "${1:-}/docker-dnat" ]] || want=$(comm -12 <(printf '%s\n' "$want") "$1/docker-dnat")
  else want=$(cat "${1:-}/docker-dnat" 2>/dev/null); fi
  [[ -z "$want" || -z "$(comm -23 <(printf '%s\n' "$want") <(docker_dnat))" ]]
}
# Snapshots up to 1.2.0 don't record this; Docker writes rules unless it was told not to.
docker_had_rules() { # snapshot-dir
  if grep -q '^docker_rules=' "$1/meta" 2>/dev/null; then grep -qx 'docker_rules=1' "$1/meta"
  else ! grep -qsE '"iptables"[[:space:]]*:[[:space:]]*false' /etc/docker/daemon.json; fi
}
# A "flush ruleset", in the rolled-back change or in the restored config, also removes the rules
# behind published container ports. Only a daemon restart makes Docker write them again.
restore_docker_rules() { # snapshot-dir
  local ids
  systemctl is-active --quiet docker 2>/dev/null && docker_had_rules "$1" || return 0
  docker_rules_present "$1" && return 0
  ids=$(timeout 20 docker ps -q 2>/dev/null)
  log "Docker's firewall rules were flushed: restarting docker so published ports work again"
  systemctl reset-failed docker.service docker.socket 2>/dev/null   # start limit: 3 a minute
  timeout 180 systemctl restart docker || return 1
  # containers without a restart policy stay down after a daemon restart
  # shellcheck disable=SC2086  # one id per word
  [[ -z "$ids" ]] || timeout 180 docker start $ids >/dev/null 2>&1 || log "WARNING: not every container started again; check 'docker ps -a'"
  local i
  for ((i = 0; i < 10; i++)); do docker_rules_present "$1" && return 0; sleep 1; done
  return 1
}

# The last step of a rollback. Until here a power loss leaves the boot unit in place, and it
# repeats the whole restore; after this, later fixes are safe from it.
end_arm() {
  sync
  remove_boot_unit || log "WARNING: cannot remove $STATE/armed or $BOOT_FILE; delete them by hand"
}

restore() { # snapshot-dir
  local dir=${1:-} tmp p o ufw_active=0 ssh_socket=0 nft_active=0 failed=() changed=() gone not_applied=()
  [[ -n "$dir" && -f "$dir/snapshot.tar" ]] || die "no snapshot found (looked at ${dir:-$STATE/latest})"
  trap '' PIPE HUP INT   # the session that watches this may drop at any moment
  log "restoring SSH/firewall/sudo/PAM config and authorized_keys from $dir"
  local rb
  rb="$dir/rolled-back-$(date +%Y%m%d-%H%M%S)"
  tmp=$(mktemp -d) || die "mktemp failed"
  tar -C "$tmp" -xpf "$dir/snapshot.tar" || { rm -rf "$tmp"; die "cannot extract snapshot"; }
  # Record the rollback before touching any file, so disarm can never report "changes kept" after it.
  date +%s > "$STATE/restored-at"
  rm -f "$STATE/restore-partial"
  if ! stop_run; then
    log "WARNING: the command started by 'run' could not be stopped; it may change the config again"
    not_applied+=("the 'run' command is still running")
  fi
  while read -r p; do
    [[ -n "$p" ]] && [[ -e "$tmp/$p" || -L "$tmp/$p" ]] || continue
    if [[ "$p" != etc/* ]] && ! safe_parent "$p"; then
      log "ERROR: /$(dirname "$p") is now missing or a symlink; /$p was NOT restored"; failed+=("/$p"); continue
    fi
    o=0:0; [[ "$p" == etc/* ]] || o=$(path_owner "$p")
    if [[ "$o" == -1 ]]; then
      log "ERROR: cannot inspect /$(dirname "$p"); /$p was NOT restored"; failed+=("/$p"); continue
    elif [[ "$o" != 0:* ]]; then
      { read_owned "$o" "${ROOT%/}/$p" "$tmp/.current" 2>/dev/null && cmp -s "$tmp/.current" "$tmp/$p"; } || changed+=("$p")
      if restore_owned "$p" "$o" "$tmp" "$rb"; then log "restored /$p"; else failed+=("/$p"); fi
      continue
    fi
    diff -rq --no-dereference "$tmp/$p" "${ROOT%/}/$p" >/dev/null 2>&1 || changed+=("$p")
    if swap_in "$tmp/$p" "${ROOT%/}/$p" "$rb/$p"; then log "restored /$p"; else failed+=("/$p"); fi
  done < "$dir/paths"
  rm -rf "$tmp"
  # Paths created AFTER the snapshot (a new /etc/nftables.conf, an ssh.socket port override) are
  # moved aside too. Snapshots without an "absent" list predate it: only the two systemd dirs.
  if [[ -f "$dir/absent" ]]; then gone=$(cat "$dir/absent")
  else gone=$(printf '%s\n' etc/systemd/system/ssh.socket.d etc/systemd/system/ssh.service.d); fi
  while read -r p; do
    [[ -n "$p" ]] && ! grep -qxF "$p" "$dir/paths" && [[ -e "${ROOT%/}/$p" || -L "${ROOT%/}/$p" ]] || continue
    if [[ "$p" != etc/* ]] && ! safe_parent "$p"; then
      log "ERROR: /$(dirname "$p") is now a symlink; /$p (created after the snapshot) was NOT removed"; failed+=("/$p (not removed)"); continue
    fi
    o=0:0; [[ "$p" == etc/* ]] || o=$(path_owner "$p")
    if [[ "$o" != 0:* ]]; then
      mkdir -p "$(dirname "$rb/$p")"
      if [[ "$o" != -1 ]] && { read_owned "$o" "${ROOT%/}/$p" "$rb/$p" 2>/dev/null; chmod 600 "$rb/$p" 2>/dev/null; as_owner "$o" rm -f -- "${ROOT%/}/$p"; }; then
        log "removed /$p (created after the snapshot)"; changed+=("$p")
      else
        log "ERROR: cannot remove /$p (created after the snapshot) as its owner"; failed+=("/$p (not removed)")
      fi
      continue
    fi
    if mkdir -p "$(dirname "$rb/$p")" && mv -T "${ROOT%/}/$p" "$rb/$p"; then
      log "removed /$p (created after the snapshot)"
      changed+=("$p")
    else
      log "ERROR: cannot move /$p (created after the snapshot) aside"
      failed+=("/$p (not removed)")
    fi
  done <<<"$gone"
  # shellcheck disable=SC1091
  [[ -f "$dir/meta" ]] && . "$dir/meta"
  date -u +%FT%TZ > "$STATE/last-restore"
  local partial=""
  if ((${#failed[@]})); then
    partial="PARTIAL: NOT restored: ${failed[*]}"
    log "ROLLBACK $partial. Fix these by hand from $dir/snapshot.tar (provider console if SSH is down)"
    echo "$partial" > "$STATE/restore-partial"
  fi

  if [[ "$SKIP_SERVICES" == 1 ]]; then
    end_arm
    log "service actions skipped (test mode); fail2ban unban skipped for: $(recorded_ip "$dir" || echo none)"
    [[ -z "$partial" ]]
    return
  fi

  if command -v visudo >/dev/null 2>&1; then
    visudo -c >/dev/null 2>&1 && log "sudoers OK" || log "WARNING: visudo -c reports a problem"
  fi

  # /run/sshd is ssh.service's RuntimeDirectory: it disappears when sshd has failed or stopped,
  # and without it even a valid config fails `sshd -t`. Recreate it before validating.
  install -d -m 0755 /run/sshd 2>/dev/null
  systemctl daemon-reload
  restore_unit_states "$dir" || not_applied+=("enable state of an ssh or firewall unit")
  # a socket started in the window would keep the port and stop ssh.service from binding it
  if grep -qE '^ssh\.socket (disabled|masked)' "$dir/units" 2>/dev/null && systemctl is-active --quiet ssh.socket 2>/dev/null; then
    if systemctl stop ssh.socket; then log "ssh.socket stopped (it was not enabled at snapshot time)"
    else log "WARNING: could not stop ssh.socket"; not_applied+=("ssh.socket still active"); fi
  fi
  # Repeated failed starts (a broken config, a restart loop) leave ssh in "start-limit-hit", and
  # systemd then refuses the start below even though the config is good again.
  systemctl reset-failed ssh.service ssh.socket 2>/dev/null
  if sshd -t 2>/dev/null || /usr/sbin/sshd -t 2>/dev/null; then
    if [[ "$ssh_socket" == 1 ]] || systemctl is-enabled --quiet ssh.socket 2>/dev/null; then
      if systemctl restart ssh.socket; then log "ssh.socket restarted"
      else log "WARNING: ssh.socket did not start"; not_applied+=("ssh.socket did not start"); fi
    fi
    if systemctl restart ssh 2>/dev/null || systemctl start ssh 2>/dev/null; then
      log "ssh (re)started (existing sessions are kept)"
    else
      log "WARNING: ssh did not start; check 'journalctl -u ssh' via the provider console"
      not_applied+=("ssh did not start")
    fi
  else
    not_applied+=("sshd -t rejects the restored config, ssh not restarted")
    log "WARNING: sshd -t fails even on the restored config: $( (sshd -t 2>&1 || true) | head -n 1). ssh NOT restarted; use the provider console"
  fi

  drop_new_nft_tables "$dir" "$rb" "${changed[@]}"
  # nftables.service started in the window: stop it, but without its ExecStop (`nft flush ruleset`),
  # which would also wipe ufw's, fail2ban's and docker's rules. Its own tables are gone above.
  if grep -qx 'nft_active=0' "$dir/meta" 2>/dev/null && systemctl is-active --quiet nftables 2>/dev/null; then
    local dropin=/run/systemd/system/nftables.service.d/zz-vps-forge-deadman.conf
    if mkdir -p "${dropin%/*}" && printf '[Service]\nExecStop=\n' > "$dropin" && systemctl daemon-reload \
       && systemctl stop nftables; then
      log "nftables.service stopped (it was inactive at snapshot time; ruleset not flushed)"
    else
      log "WARNING: could not stop nftables.service"
      not_applied+=("nftables.service still active")
    fi
    rm -f "$dropin"; systemctl daemon-reload
  fi

  local f2b_restart=0
  if [[ " ${changed[*]} " == *" etc/iptables "* ]] && systemctl is-active --quiet netfilter-persistent 2>/dev/null; then
    # flushes the tables it loads, Docker's chains included: restore_docker_rules puts those back
    if netfilter-persistent reload >/dev/null 2>&1; then
      log "netfilter-persistent reloaded with the previous /etc/iptables rules"; f2b_restart=1
    else
      log "WARNING: 'netfilter-persistent reload' failed"; not_applied+=("/etc/iptables rules not loaded")
    fi
  fi

  # Before ufw: a table named "ip filter" in this config holds ufw's chains, and the reload
  # below writes them again.
  if [[ "$nft_active" == 1 && -f /etc/nftables.conf ]]; then
    local keep=0
    { [[ "$ufw_active" == 1 ]] || systemctl is-active --quiet docker 2>/dev/null; } && keep=1
    if reload_nftables "$rb" "$keep"; then log "nftables ruleset reloaded"; f2b_restart=1
    else log "WARNING: the restored /etc/nftables.conf could not be loaded"; not_applied+=("/etc/nftables.conf not loaded"); fi
  fi

  while read -r p; do
    [[ -n "$p" ]] || continue
    log "WARNING: nftables table $p differs from the snapshot; its rules at arm are in $dir/nft-own"
    not_applied+=("nftables table $p differs from the snapshot")
  done < <(restore_nft_tables "$dir")

  local ufw_now; ufw_now=$(ufw_state)
  if [[ "$ufw_active" == 1 && "$ufw_now" == active ]]; then
    if ufw reload >/dev/null; then log "ufw reloaded with previous rules"
    else log "WARNING: 'ufw reload' failed"; not_applied+=("ufw reload failed"); fi
  elif [[ "$ufw_active" == 1 ]]; then
    if ufw --force enable >/dev/null; then log "ufw re-enabled with previous rules"
    else log "WARNING: 'ufw enable' failed"; not_applied+=("ufw enable failed"); fi
  elif [[ "$ufw_now" == active || "$ufw_now" == unknown ]]; then
    if ufw --force disable >/dev/null; then log "ufw disabled (it was inactive before arm)"
    else log "WARNING: 'ufw disable' failed"; not_applied+=("ufw may still be active"); fi
  fi

  restore_base_chains "$dir" || not_applied+=("iptables INPUT/OUTPUT differ from the snapshot")
  restore_docker_rules "$dir" || not_applied+=("Docker's firewall rules are missing: systemctl restart docker")
  while read -r p; do
    [[ -n "$p" ]] || continue
    log "WARNING: nftables table $p appeared after arm, no config declares it, and it can block logins. If it isn't a service's: nft delete table $p"
    not_applied+=("unknown new nftables table $p")
  done < <(unknown_nft_tables "$dir")
  if ((f2b_restart)) && systemctl is-active --quiet fail2ban 2>/dev/null; then
    systemctl restart fail2ban || { log "WARNING: fail2ban did not restart"; not_applied+=("fail2ban did not restart"); }
  fi

  unban_client "$dir" || not_applied+=("$(recorded_ip "$dir") may still be banned by fail2ban")

  if ((${#not_applied[@]})); then
    local list; list=$(printf '; %s' "${not_applied[@]}")
    partial="${partial:-PARTIAL:}${partial:+;} NOT applied: ${list:2}"
    echo "$partial" > "$STATE/restore-partial"
  fi
  end_arm
  if [[ -n "$partial" ]]; then
    log "restore INCOMPLETE ($partial); the config that was replaced is kept in $rb"
  else
    log "restore complete; the config that was replaced is kept in $rb"
  fi
  if [[ -x /usr/local/bin/vps-notify ]]; then
    /usr/local/bin/vps-notify "Deadman fired" "SSH/firewall config on $(hostname) was rolled back to $(basename "$dir")${partial:+. $partial}" high >/dev/null 2>&1 || true
  fi
  command -v wall >/dev/null 2>&1 && echo "vps-forge deadman: config rolled back to $(basename "$dir")${partial:+. $partial}" | wall 2>/dev/null
  [[ -z "$partial" ]]
}

arm() { # minutes ip: caller holds the lock; dies unless the timer is set
  local min=$1 ip=$2 self dir ip_note boot_note at
  if is_armed; then
    die "already armed. Disarm first (re-arming would snapshot a possibly broken state)"
  fi
  if restore_running; then
    die "a rollback is running right now; wait for it to finish ('vps-forge-deadman status')"
  fi
  if boot_restore_pending; then
    die "the previous arm's rollback has not run yet (the server rebooted while armed; $BOOT_UNIT rolls back to $(basename "$(cat "$STATE/armed" 2>/dev/null)")). Wait for it ('vps-forge-deadman status'), or keep the current config with 'vps-forge-deadman disarm'"
  fi
  self=$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null)
  [[ -n "$self" && -f "$self" ]] || die "run from an installed file (install -m 755 deadman.sh /usr/local/sbin/vps-forge-deadman), not via a pipe"
  if [[ -f /var/run/reboot-required ]]; then
    log "NOTE: a reboot is pending. Don't reboot while armed: the change would be rolled back at boot"
  fi
  dir=$(snapshot) || exit 1
  if [[ -n "$ip" ]]; then
    echo "$ip" > "$dir/unban-ip" || die "cannot write $dir/unban-ip"
    ip_note="fail2ban unban on rollback: $ip"
  else
    ip_note="no client IP found, pass --ip ADDR to unban it on rollback"
  fi
  install -d -m 700 "$STATE/bin" && install -m 700 "$self" "$STATE/bin/deadman.sh" \
    || die "cannot install $STATE/bin/deadman.sh"
  # a new arm starts a new session: an older rollback no longer counts
  rm -f "$STATE/restored-at" "$STATE/restore-partial" && date +%s > "$STATE/armed-at" || die "cannot write $STATE/armed-at"
  if install_boot_unit "$dir" && echo "$dir" > "$STATE/armed"; then
    boot_note="a reboot while armed also rolls back"
  else
    rm -f "$STATE/armed-at"; remove_boot_unit
    die "could not install $BOOT_UNIT: a reboot while armed would skip the rollback. NOT armed, change nothing"
  fi
  # the arm's identity: the timer and the boot unit roll back only while it names their snapshot
  echo "$dir" > "$STATE/armed-snapshot" || { rm -f "$STATE/armed-at"; remove_boot_unit; die "cannot write $STATE/armed-snapshot"; }
  if [[ "$SKIP_SERVICES" == 1 ]]; then
    log "ARMED (test mode: no timer scheduled, snapshot $(basename "$dir"); $boot_note; $ip_note)"
    return 0
  fi
  systemctl stop "$UNIT.timer" 2>/dev/null; systemctl reset-failed "$UNIT.service" "$UNIT.timer" 2>/dev/null
  systemd-run --quiet --collect --unit="$UNIT" --description="vps-forge deadman rollback" \
    --on-active="${min}m" --timer-property=AccuracySec=1s \
    /bin/bash "$STATE/bin/deadman.sh" restore --armed "$dir" || { rm -f "$STATE/armed-at"; remove_boot_unit; die "systemd-run failed"; }
  at=$(date -d "+${min} min" +%H:%M:%S 2>/dev/null || echo "in ${min} min")
  log "ARMED: rollback at $at unless you run 'vps-forge-deadman disarm' (snapshot $(basename "$dir"); $boot_note; $ip_note)"
}
check_arm_args() { # sets min and ip
  if [[ -n "$ip" ]]; then valid_ip "$ip" || die "--ip: not an IP address: $ip"
  else ip=$(client_ip) || ip=""; fi
  [[ "$min" =~ ^[0-9]+$ ]] && (( min >= 1 && min <= 120 )) || die "MINUTES must be 1..120"
  [[ "$SKIP_SERVICES" == 1 || -d /run/systemd/system ]] || die "systemd is not running; cannot schedule a rollback"
}

# `run -- bash -s` executes its stdin while it is still arriving, so a dropped session would leave
# half a script applied. Take all of it first. A dropped session looks like a normal end of input,
# but then nobody reads our output any more either: the echo fails, and nothing is started. When
# stderr goes elsewhere, or the sender itself broke off, only --stdin-size can tell.
reads_script() { # command... : a shell that takes its script from stdin
  local o stdin=1
  while [[ "${1:-}" =~ ^((/usr)?/bin/)?(env|sudo|nohup)$|^-[nEHi]$|^[A-Za-z_][A-Za-z0-9_]*= ]]; do shift; done
  [[ "${1##*/}" =~ ^(bash|sh|dash)$ ]] || return 1
  shift
  while (($#)); do
    o=$1; shift
    case "$o" in
      --|-) break ;;
      --rcfile|--init-file) shift ;;
      --*) ;;
      [-+]*) [[ "$o" != -*c* ]] || return 1
        [[ "$o" != -*s* ]] || stdin=0
        [[ "$o" != *[oO]* ]] || shift ;;
      *) set -- "$o"; break ;;
    esac
  done
  ((stdin == 0 || $# == 0)) || [[ "$1" =~ ^(/dev/stdin|/dev/fd/0|/proc/self/fd/0)$ ]]
}
spool_stdin() { # [bytes] -> stdin now comes from a complete, already deleted file
  local f n
  f=$(mktemp "$RUN_DIR/stdin.XXXXXX") && exec 6>"$f" 7<"$f" || die "cannot write to $RUN_DIR"
  rm -f "$f"
  cat >&6 || die "could not read the script from stdin; the command was NOT started"
  n=$(stat -Lc %s /proc/self/fd/7)
  [[ -z "${1:-}" || "$n" == "$1" ]] || die "stdin has $n bytes, not $1: it was cut off or changed; the command was NOT started"
  { sleep 0.3; echo "deadman: script received ($n bytes)"; } >&2 2>/dev/null || exit 1
  exec <&7 6>&- 7<&-
}
# Runs the command in RUN_UNIT and returns its exit status. The command line goes through a file:
# older systemd-run versions expand $VAR and %x in arguments. The lock is held until the unit is
# up, so no restore or disarm can slip in between, and is closed for the command itself.
run_unit() { # command...
  local f v pid rc
  local -a env=()
  for v in PATH HOME USER LOGNAME SHELL TERM LANG DEBIAN_FRONTEND SUDO_USER SUDO_UID SUDO_GID SSH_CLIENT SSH_CONNECTION; do
    [[ -n "${!v:-}" ]] && env+=("$v=${!v}")
  done
  f=$(mktemp "$RUN_DIR/argv.XXXXXX") || die "cannot write to $RUN_DIR"
  printf '%s\0' "$PWD" env "${env[@]}" VPS_FORGE_IN_RUN=1 "$@" > "$f" || { rm -f "$f"; die "cannot write $f"; }
  systemctl reset-failed "$RUN_UNIT" 2>/dev/null
  systemd-run --quiet --collect --pipe --wait --unit="$RUN_UNIT" --description="vps-forge deadman: guarded command" \
    --property=TimeoutStopSec=5 --property=KillMode=control-group \
    /bin/bash "$STATE/bin/deadman.sh" __exec "$f" <&0 9>&- &
  pid=$!
  # __exec deletes the file as its first step: from then on the unit is visible to the others
  while [[ -e "$f" ]] && kill -0 "$pid" 2>/dev/null; do sleep 0.05; done
  rm -f "$f"
  exec 9>&-
  wait "$pid"; rc=$?
  return "$rc"
}

cmd=${1:-}; shift || true
case "$cmd" in
  arm)
    need_root; not_inside_run arm
    min=5 ip=""
    while (($#)); do
      case "$1" in
        --ip) [[ $# -ge 2 ]] || die "--ip needs an address"; ip=$2; shift 2 ;;
        --ip=*) ip=${1#--ip=}; shift ;;
        *) min=$1; shift ;;
      esac
    done
    check_arm_args
    lock 10 || die "another vps-forge-deadman command is running; try again"
    arm "$min" "$ip"
    ;;
  run)
    need_root; not_inside_run run
    min="" ip="" size=""
    while (($#)); do
      case "$1" in
        --minutes) [[ $# -ge 2 ]] || die "--minutes needs a number"; min=$2; shift 2 ;;
        --minutes=*) min=${1#--minutes=}; shift ;;
        --ip) [[ $# -ge 2 ]] || die "--ip needs an address"; ip=$2; shift 2 ;;
        --ip=*) ip=${1#--ip=}; shift ;;
        --stdin-size) [[ $# -ge 2 ]] || die "--stdin-size needs a number"; size=$2; shift 2 ;;
        --stdin-size=*) size=${1#*=}; shift ;;
        --) shift; break ;;
        *) die "usage: run [--minutes N] [--ip ADDR] [--stdin-size BYTES] -- COMMAND [ARG...] (the -- is required)" ;;
      esac
    done
    (($#)) || die "usage: run [--minutes N] [--ip ADDR] -- COMMAND [ARG...]"
    [[ -z "$size" || "$size" =~ ^[0-9]+$ ]] || die "--stdin-size needs a number"
    given=$min; min=${min:-5}
    check_arm_args
    trap '' PIPE   # a dropped session must not kill this process between arm and start
    if [[ "$SKIP_SERVICES" != 1 ]]; then
      install -d -m 700 "$RUN_DIR" || die "cannot create $RUN_DIR"
      if [[ -n "$size" ]] || { reads_script "$@" && [[ ! -t 0 ]]; }; then spool_stdin "$size"; fi
    fi
    lock 10 || die "another vps-forge-deadman command is running; the command was NOT started"
    run_active && die "a command started by 'run' is still going; the new one was NOT started"
    if is_armed; then
      [[ -z "$given" ]] || die "already armed: --minutes would not apply. Use 'extend $given' first; the command was NOT started"
      log "already armed: the command runs under the existing timer and snapshot" >&2
    else
      arm "$min" "$ip" >&2
    fi
    if [[ "$SKIP_SERVICES" == 1 ]]; then (umask 022; unset LC_ALL; exec 9>&-; VPS_FORGE_IN_RUN=1 "$@"); rc=$?
    else run_unit "$@"; rc=$?; fi
    if rolled_back_since_arm || restore_running; then
      if restore_running; then report_running; else report_rollback; fi
      exit 3
    fi
    if ((rc)); then
      echo "deadman: the command FAILED (exit $rc). Still ARMED: fix it, or undo everything now with 'vps-forge-deadman restore'." >&2
    else
      echo "deadman: the command finished (exit 0). Still ARMED." >&2
    fi
    echo "deadman: test from a NEW connection; it keeps the change only if the login works:" >&2
    echo "  ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'" >&2
    exit "$rc"
    ;;
  __exec) # internal: the body of RUN_UNIT
    f=${1:-}
    [[ "$f" == "$RUN_DIR"/argv.* ]] && mapfile -d '' -t argv < "$f" && rm -f "$f" && ((${#argv[@]} > 1)) || die "no command to run"
    umask 022
    unset LC_ALL
    trap '' PIPE
    cd "${argv[0]}" 2>/dev/null || cd /
    # The output goes through tee, which outlives the SSH session it writes to; writing straight
    # to a closed session would fail the command halfway through its change.
    exec 4> >(exec tee -p /dev/null 2>/dev/null); tee_out=$!
    exec 5> >(exec tee -p /dev/null >&2 2>/dev/null); tee_err=$!
    (trap - PIPE; exec "${argv[@]:1}") >&4 2>&5 4>&- 5>&-; rc=$?
    exec 4>&- 5>&-
    # let tee write the rest; a process the command left behind may hold the pipe open for ever
    for ((i = 0; i < 40; i++)); do kill -0 "$tee_out" 2>/dev/null || kill -0 "$tee_err" 2>/dev/null || break; sleep 0.05; done
    exit "$rc"
    ;;
  extend)
    need_root; not_inside_run extend
    min=${1:-}
    [[ "$min" =~ ^[0-9]+$ ]] && (( min >= 1 && min <= 120 )) || die "usage: extend MINUTES (1..120)"
    lock 10 || die "another vps-forge-deadman command is running; NOT extended. Try again"
    if rolled_back_since_arm; then report_rollback; exit 3; fi
    if restore_running; then report_running; exit 3; fi
    is_armed || die "not armed: nothing to extend"
    dir=$(cat "$STATE/armed-snapshot" 2>/dev/null)
    [[ -n "$dir" && -d "$dir" ]] || die "no armed snapshot recorded; NOT extended"
    if [[ "$SKIP_SERVICES" == 1 ]]; then
      log "EXTENDED (test mode: no timer scheduled, snapshot $(basename "$dir"))"
      exit 0
    fi
    systemctl stop "$UNIT.timer" || die "could not stop $UNIT.timer; the old rollback time still holds"
    # the timer may have fired between the checks above and the stop
    if rolled_back_since_arm; then report_rollback; exit 3; fi
    if restore_running; then report_running; exit 3; fi
    systemctl reset-failed "$UNIT.service" "$UNIT.timer" 2>/dev/null
    if ! systemd-run --quiet --collect --unit="$UNIT" --description="vps-forge deadman rollback"         --on-active="${min}m" --timer-property=AccuracySec=1s         /bin/bash "$STATE/bin/deadman.sh" restore --armed "$dir"; then
      # no timer now means no rollback: an unverified change must not outlive the arm
      log "systemd-run failed while extending: rolling back now"
      restore "$dir"; exit 1
    fi
    at=$(date -d "+${min} min" +%H:%M:%S 2>/dev/null || echo "in ${min} min")
    log "EXTENDED: rollback at $at unless you run 'vps-forge-deadman disarm' (snapshot $(basename "$dir"))"
    ;;
  disarm)
    need_root; not_inside_run disarm
    # a long rollback holds the lock: report it (exit 3) rather than "try again"
    if restore_running; then report_running; exit 3; fi
    lock 30 || die "another vps-forge-deadman command is running; NOT disarmed. Try again"
    # Never stop a running restore: a half-swapped /etc/ssh is worse than either state.
    if rolled_back_since_arm; then report_rollback; exit 3; fi
    if restore_running; then report_running; exit 3; fi
    run_active && die "the command started by 'run' is still going; NOT disarmed. Wait for it to finish, then test and disarm"
    if is_armed; then
      if [[ "$SKIP_SERVICES" != 1 ]]; then
        systemctl stop "$UNIT.timer" || die "could not stop $UNIT.timer; the rollback may still fire"
      fi
      # the timer may have elapsed between the checks above and the stop
      if rolled_back_since_arm; then report_rollback; exit 3; fi
      if restore_running; then report_running; exit 3; fi
      remove_boot_unit || die "cannot remove $STATE/armed or $BOOT_FILE: the next reboot would roll back. Delete them by hand"
      rm -f "$STATE/armed-at" || die "cannot remove $STATE/armed-at"
      log "disarmed: changes kept"
    elif [[ -f "$STATE/armed-at" ]]; then
      remove_boot_unit || die "cannot remove $STATE/armed or $BOOT_FILE: the next reboot would roll back. Delete them by hand"
      rm -f "$STATE/armed-at"
      log "WARNING: no rollback timer was waiting, but no rollback was recorded either; changes kept"
    else
      log "not armed"
    fi
    ;;
  status)
    if is_armed; then
      echo "ARMED"; systemctl list-timers "$UNIT.timer" --no-pager 2>/dev/null | sed -n '1,2p'
    else
      echo "not armed"
    fi
    run_active && echo "a command started by 'run' is still going"
    [[ -f "$STATE/armed" ]] && echo "reboot protection: on ($BOOT_UNIT rolls back to $(basename "$(cat "$STATE/armed")") at boot)"
    if rolled_back_since_arm; then
      echo "ROLLED BACK since the last arm (at $(cat "$STATE/last-restore" 2>/dev/null || echo '?')): changes were NOT kept"
    elif [[ -f "$STATE/last-restore" ]]; then
      echo "last rollback: $(cat "$STATE/last-restore")"
    fi
    [[ -s "$STATE/restore-partial" ]] && echo "that rollback was $(cat "$STATE/restore-partial")"
    echo "snapshots:"; find "$STATE" -mindepth 1 -maxdepth 1 -type d -name '20*' -printf '  %f\n' 2>/dev/null | sort
    exit 0   # nothing found (never armed) is not an error
    ;;
  restore)
    need_root; not_inside_run restore
    if [[ "${1:-}" == --armed ]]; then
      # internal: the timer and the boot unit. Never wait forever: a skipped rollback is a lockout.
      lock 300 || log "WARNING: $STATE/lock still held after 5 minutes; rolling back anyway"
      if [[ -z "${2:-}" || "$(cat "$STATE/armed-snapshot" 2>/dev/null)" != "$2" ]]; then
        log "not rolling back to $(basename "${2:-?}"): it is not the armed snapshot any more (disarmed, already rolled back, or armed again)"
        exit 0
      fi
      restore "$2"; exit
    fi
    if [[ "${1:-}" == --in-unit ]]; then # internal: the body of RESTORE_UNIT
      : > "$STATE/restore-unit-started"
      lock 60 || die "another vps-forge-deadman command is running; try again"
      is_armed && systemctl stop "$UNIT.timer"
      restore "$2"; exit
    fi
    restore_running && die "a rollback is running right now; wait for it to finish ('vps-forge-deadman status')"
    dir=${1:-}
    [[ -n "$dir" ]] || dir=$(cat "$STATE/armed-snapshot" 2>/dev/null)
    [[ -n "$dir" ]] || dir=$(readlink -f "$STATE/latest" 2>/dev/null)
    [[ -n "$dir" && -f "$dir/snapshot.tar" ]] || die "no snapshot found (looked at ${dir:-$STATE/latest})"
    dir=$(readlink -f "$dir")
    self=$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null)
    # In a systemd service of its own, so that it ends the job even if this session drops: the
    # restore itself restarts ssh and the firewall, and it has already stopped the timer.
    if [[ "$SKIP_SERVICES" != 1 && "$ROOT" == / && -d /run/systemd/system && -f "$self" ]]; then
      rm -f "$STATE/restore-unit-started"
      systemctl reset-failed "$RESTORE_UNIT" 2>/dev/null
      systemd-run --quiet --collect --pipe --wait --unit="$RESTORE_UNIT" --description="vps-forge deadman: manual rollback" \
        /bin/bash "$self" restore --in-unit "$dir" </dev/null; rc=$?
      [[ $rc != 0 && ! -e "$STATE/restore-unit-started" ]] || exit "$rc"
      log "systemd-run failed: rolling back in this session"
    fi
    lock 60 || die "another vps-forge-deadman command is running; try again"
    is_armed && [[ "$SKIP_SERVICES" != 1 ]] && systemctl stop "$UNIT.timer"
    restore "$dir"
    ;;
  snapshot)
    need_root
    lock 30 || die "another vps-forge-deadman command is running; try again"
    dir=$(snapshot) || exit 1
    log "snapshot saved: $dir"
    ;;
  client-ip)
    client_ip || die "no SSH client found for this session (run it inside an SSH session; sudo is fine)"
    ;;
  -h|--help|help|"") usage ;;
  *) usage >&2; exit 2 ;;
esac
