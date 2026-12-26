#!/usr/bin/env bash
# deadman.sh snapshot/restore round trip in a fake root (VPS_FORGE_ROOT). No services are touched.
# Needs root, or a user namespace: tests/run.sh runs it under `unshare -r` when not root.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
# shellcheck source=tests/lib.sh
. tests/lib.sh
DEADMAN=$SKILL/scripts/deadman.sh

R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
export VPS_FORGE_ROOT="$R" VPS_FORGE_SKIP_SERVICES=1
mkdir -p "$R/etc/ssh/sshd_config.d" "$R/etc/ufw" "$R/etc/sudoers.d"
echo "PasswordAuthentication yes" > "$R/etc/ssh/sshd_config.d/00-test.conf"
echo "rules-v1" > "$R/etc/ufw/user.rules"
echo "admin ALL=(ALL) ALL" > "$R/etc/sudoers.d/admin"; chmod 440 "$R/etc/sudoers.d/admin"

out=$(bash "$DEADMAN" status 2>&1); rc=$?
[[ $rc == 0 && "$out" == "not armed"* ]] && ok "status before the first arm: exit 0, not armed" || bad "first status: rc=$rc $out"
bash "$DEADMAN" snapshot >/dev/null || { bad "deadman snapshot"; finish; }
[[ -f "$R/var/lib/vps-forge/deadman/latest/snapshot.tar" ]] && ok "snapshot written" || bad "no snapshot.tar"

# A risky change: passwords off, a new drop-in, new firewall rules, a socket override, sudo edited.
echo "PasswordAuthentication no" > "$R/etc/ssh/sshd_config.d/00-test.conf"
echo "broken" > "$R/etc/ssh/sshd_config.d/01-new.conf"
echo "rules-v2" > "$R/etc/ufw/user.rules"
mkdir -p "$R/etc/systemd/system/ssh.socket.d"; echo "[Socket]" > "$R/etc/systemd/system/ssh.socket.d/port.conf"
echo "admin ALL=(ALL) NOPASSWD:ALL" > "$R/etc/sudoers.d/admin"

bash "$DEADMAN" restore >/dev/null || bad "deadman restore exited non-zero"
grep -q yes "$R/etc/ssh/sshd_config.d/00-test.conf" && ok "changed sshd drop-in restored" || bad "sshd drop-in not restored"
[[ ! -e "$R/etc/ssh/sshd_config.d/01-new.conf" ]] && ok "drop-in added after the snapshot removed" || bad "new drop-in survived"
grep -q rules-v1 "$R/etc/ufw/user.rules" && ok "ufw rules restored" || bad "ufw rules not restored"
[[ ! -e "$R/etc/systemd/system/ssh.socket.d" ]] && ok "ssh.socket override created after the snapshot moved aside" || bad "ssh.socket.d survived"
grep -q 'ALL=(ALL) ALL' "$R/etc/sudoers.d/admin" && ok "sudoers restored" || bad "sudoers not restored"
[[ "$(stat -c %a "$R/etc/sudoers.d/admin")" == 440 ]] && ok "sudoers mode 440 kept" || bad "sudoers mode is $(stat -c %a "$R/etc/sudoers.d/admin")"
rb=$(find "$R/var/lib/vps-forge/deadman/latest/" -maxdepth 1 -name 'rolled-back-*' | head -n 1)
[[ -n "$rb" ]] && grep -q 'NOPASSWD' "$rb/etc/sudoers.d/admin" && ok "replaced config kept in $(basename "$rb")" || bad "rolled-back copy missing"

# authorized_keys: root's file and every login-shell account's file are in the snapshot.
mkdir -p "$R/root/.ssh" "$R/home/admin/.ssh" "$R/home/svc/.ssh" "$R/home/evil" "$R/elsewhere"
printf 'root:x:0:0:root:/root:/bin/bash\nadmin:x:1000:1000::/home/admin:/bin/bash\nsvc:x:998:998::/home/svc:/usr/sbin/nologin\nevil:x:1001:1001::/home/evil:/bin/bash\nnew:x:1002:1002::/home/new:/bin/bash\n' > "$R/etc/passwd"
echo "ssh-ed25519 AAAAroot user@laptop" > "$R/root/.ssh/authorized_keys"
echo "ssh-ed25519 AAAAadmin user@laptop" > "$R/home/admin/.ssh/authorized_keys"
echo "ssh-ed25519 AAAAsvc svc" > "$R/home/svc/.ssh/authorized_keys"
chmod 600 "$R/root/.ssh/authorized_keys" "$R/home/admin/.ssh/authorized_keys"
ln -s "$R/elsewhere" "$R/home/evil/.ssh"   # a symlinked ~/.ssh must never be followed
echo "outside" > "$R/elsewhere/authorized_keys"
bash "$DEADMAN" snapshot >/dev/null || bad "deadman snapshot with authorized_keys"
P="$R/var/lib/vps-forge/deadman/latest/paths"
grep -qxF root/.ssh/authorized_keys "$P" && grep -qxF home/admin/.ssh/authorized_keys "$P" \
  && ok "root's and the admin's authorized_keys are in the snapshot" || bad "authorized_keys missing from the snapshot: $(tr '\n' ' ' < "$P")"
! grep -q 'home/svc\|home/evil' "$P" && ok "nologin accounts and symlinked ~/.ssh are left out" || bad "snapshot has svc or evil: $(tr '\n' ' ' < "$P")"
: > "$R/root/.ssh/authorized_keys"                                 # root's file emptied
echo "ssh-ed25519 AAAAwrong typo" > "$R/home/admin/.ssh/authorized_keys"   # admin key overwritten
echo "planted" > "$R/elsewhere/authorized_keys"
bash "$DEADMAN" restore >/dev/null || bad "restore with authorized_keys exited non-zero"
grep -q AAAAroot "$R/root/.ssh/authorized_keys" && ok "emptied root authorized_keys restored" || bad "root authorized_keys not restored"
grep -q AAAAadmin "$R/home/admin/.ssh/authorized_keys" && ok "overwritten admin authorized_keys restored" || bad "admin authorized_keys not restored"
[[ "$(stat -c %a "$R/home/admin/.ssh/authorized_keys")" == 600 ]] && ok "authorized_keys mode 600 kept" || bad "authorized_keys mode is $(stat -c %a "$R/home/admin/.ssh/authorized_keys")"
grep -q planted "$R/elsewhere/authorized_keys" && ok "the target of a symlinked ~/.ssh is untouched" || bad "rollback wrote through a symlinked ~/.ssh"
# a home whose ~/.ssh became a symlink after the snapshot is skipped, not written through
bash "$DEADMAN" snapshot >/dev/null || bad "second snapshot"
mv "$R/home/admin/.ssh" "$R/admin-ssh-real"; ln -s "$R/elsewhere" "$R/home/admin/.ssh"
bash "$DEADMAN" restore >/dev/null 2>&1 && bad "restore through a symlinked ~/.ssh reported success" || ok "restore refuses a ~/.ssh that became a symlink"
grep -q planted "$R/elsewhere/authorized_keys" && ok "nothing written through the new symlink" || bad "rollback wrote through the new symlink"
rm -f "$R/home/admin/.ssh"; mv "$R/admin-ssh-real" "$R/home/admin/.ssh"
rm -f "$R/var/lib/vps-forge/deadman/restore-partial"

# Homes root doesn't own are read and written with the owner's rights (needs real root: chown).
if chown 65534:65534 "$R/home/admin" 2>/dev/null && command -v setpriv >/dev/null; then
  chmod 755 "$R"   # mktemp -d is 700; a real / is open to every user
  chown -R 65534:65534 "$R/home/admin"
  echo "SECRET-ROOT-ONLY" > "$R/etc/secret"; chmod 600 "$R/etc/secret"
  mkdir -p "$R/home/new/.ssh"; ln -sfn "$R/etc/secret" "$R/home/new/.ssh/authorized_keys"
  chown -R -h 65534:65534 "$R/home/new"
  bash "$DEADMAN" snapshot >/dev/null 2>&1 || bad "snapshot with a nobody-owned home"
  T="$R/var/lib/vps-forge/deadman/latest/snapshot.tar"
  ! tar -xOf "$T" 2>/dev/null | grep -q SECRET-ROOT-ONLY && ok "a user's symlink to a root-only file is not copied into the snapshot" \
    || bad "the snapshot holds a root-only file reached through a user's symlink"
  tar --numeric-owner -tvf "$T" home/admin/.ssh/authorized_keys 2>/dev/null | grep -q '65534/65534' \
    && ok "the user's authorized_keys is in the snapshot with its owner" || bad "the user's authorized_keys is missing from the snapshot or lost its owner"
  setpriv --reuid=65534 --regid=65534 --clear-groups sh -c 'echo "ssh-ed25519 AAAAwrong typo" > "$1"' sh "$R/home/admin/.ssh/authorized_keys"
  rm -f "$R/home/new/.ssh/authorized_keys"
  bash "$DEADMAN" restore >/dev/null 2>&1
  grep -q AAAAadmin "$R/home/admin/.ssh/authorized_keys" && ok "authorized_keys in a nobody-owned home restored" || bad "authorized_keys in a nobody-owned home not restored"
  [[ "$(stat -c %u:%a "$R/home/admin/.ssh/authorized_keys")" == 65534:600 ]] && ok "restored as its owner, mode 600" \
    || bad "restored file is $(stat -c %u:%a "$R/home/admin/.ssh/authorized_keys"), want 65534:600"
  ! grep -qs SECRET-ROOT-ONLY "$R/home/new/.ssh/authorized_keys" && grep -q SECRET-ROOT-ONLY "$R/etc/secret" \
    && ok "no root-only content written into a user's home" || bad "root-only content leaked into a user's home"
  # a file the user created after the snapshot is removed with the user's rights
  bash "$DEADMAN" snapshot >/dev/null 2>&1
  setpriv --reuid=65534 --regid=65534 --clear-groups sh -c 'echo "ssh-ed25519 AAAAlate" > "$1"' sh "$R/home/new/.ssh/authorized_keys"
  bash "$DEADMAN" restore >/dev/null 2>&1
  [[ ! -e "$R/home/new/.ssh/authorized_keys" ]] && ok "a key file created after the snapshot is moved aside" || bad "a key file created after the snapshot survived"
  # Root's rights are never used inside a user's home: where the owner can't write, nothing is written.
  bash "$DEADMAN" snapshot >/dev/null 2>&1
  setpriv --reuid=65534 --regid=65534 --clear-groups sh -c 'echo "ssh-ed25519 AAAAuser-own" > "$1"' sh "$R/home/admin/.ssh/authorized_keys"
  chmod 500 "$R/home/admin/.ssh"
  bash "$DEADMAN" restore >/dev/null 2>&1 && bad "restore into a home the owner can't write reported success" \
    || { grep -q AAAAuser-own "$R/home/admin/.ssh/authorized_keys" && ok "no write with root's rights in a home the owner can't write" \
         || bad "the rollback wrote into a home with root's rights"; }
  chmod 700 "$R/home/admin/.ssh"
  # Hostile key files and shared paths are left out instead of read or trusted.
  ln -sfn /dev/zero "$R/home/new/.ssh/authorized_keys"
  mkdir -p "$R/home/fifo/.ssh" "$R/home/big/.ssh" "$R/srv/shared/grp/.ssh" "$R/home/two/.ssh"
  mkfifo "$R/home/fifo/.ssh/authorized_keys"
  head -c 2097152 /dev/zero > "$R/home/big/.ssh/authorized_keys"
  echo "ssh-ed25519 AAAAgrp" > "$R/srv/shared/grp/.ssh/authorized_keys"; chmod 775 "$R/srv/shared"
  echo "ssh-ed25519 AAAAtwo" > "$R/home/two/.ssh/authorized_keys"
  chown -R -h 65534:65534 "$R/home/new" "$R/home/fifo" "$R/home/big"
  chown 65534:65534 "$R/home/two"; chown -R 65533:65533 "$R/home/two/.ssh"
  cp "$R/etc/passwd" "$R/passwd.bak"
  printf 'new:x:1002:1002::/home/new:/bin/bash\nfifo:x:1003:1003::/home/fifo:/bin/bash\nbig:x:1004:1004::/home/big:/bin/bash\ngrp:x:1005:1005::/srv/shared/grp:/bin/bash\ntwo:x:1006:1006::/home/two:/bin/bash\n' >> "$R/etc/passwd"
  timeout 60 bash "$DEADMAN" snapshot >/dev/null 2>&1 && ok "snapshot finishes with /dev/zero, a FIFO and a 2 MiB key file" || bad "snapshot hung or failed on hostile key files"
  P="$R/var/lib/vps-forge/deadman/latest/paths"
  ! grep -qE 'home/(new|fifo|big)/' "$P" && ok "non-regular and oversized key files are left out" || bad "hostile key files in the snapshot: $(grep home/ "$P" | tr '\n' ' ')"
  ! grep -qE 'srv/shared/grp/|home/two/' "$P" && ok "a group-writable root dir or two owners on the way: path left alone" \
    || bad "untrusted path in the snapshot: $(grep -E 'srv|two' "$P" | tr '\n' ' ')"
  (( $(du -sk "$R/var/lib/vps-forge/deadman/latest" | cut -f1) < 1024 )) && ok "the snapshot stays small" || bad "the snapshot grew past 1 MiB"
  mv "$R/passwd.bak" "$R/etc/passwd"; rm -rf "$R/home/fifo" "$R/home/big" "$R/home/two" "$R/srv/shared"
  chown -R 0:0 "$R/home/admin" "$R/home/new"; rm -rf "$R/home/new" "$R/etc/secret"
  rm -f "$R/var/lib/vps-forge/deadman/restore-partial"
else
  echo "  skip owner-rights restore (needs real root and setpriv)"
fi

# disarm must tell "changes kept" apart from "already rolled back" (exit 3).
S="$R/var/lib/vps-forge/deadman"
bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm (test mode) failed"
[[ -f "$S/armed-at" ]] && ok "arm writes the armed-at marker" || bad "no armed-at marker after arm"
BU="$R/etc/systemd/system/vps-forge-deadman-boot.service"
[[ -f "$S/armed" && -L "$R/etc/systemd/system/multi-user.target.wants/vps-forge-deadman-boot.service" ]] \
  && grep -qxF "ConditionPathExists=$S/armed" "$BU" && grep -q "^ExecStart=/bin/bash $S/bin/deadman.sh restore --armed $S/20" "$BU" \
  && ! grep -q '^Before=' "$BU" \
  && ok "arm installs the boot-time rollback unit" || bad "boot unit or armed marker missing/wrong after arm"
bash "$DEADMAN" arm 5 >/dev/null 2>&1 && bad "second arm accepted while armed" || ok "second arm refused while armed"
for m in 0 121 x ""; do
  bash "$DEADMAN" extend $m >/dev/null 2>&1 && bad "extend accepted '$m'"
done
snap=$(cat "$S/armed-snapshot")
out=$(bash "$DEADMAN" extend 15 2>&1); rc=$?
[[ $rc == 0 && "$out" == *EXTENDED* && "$(cat "$S/armed-snapshot")" == "$snap" && -f "$S/armed-at" ]] \
  && ok "extend while armed keeps the same snapshot and arm" || bad "extend while armed: rc=$rc out=$out"
out=$(bash "$DEADMAN" disarm 2>&1); rc=$?
[[ $rc == 0 && "$out" == *"changes kept"* ]] && ok "disarm while armed: exit 0, changes kept" || bad "disarm while armed: rc=$rc out=$out"
[[ ! -f "$S/armed-at" ]] && ok "disarm removes the armed-at marker" || bad "armed-at survived disarm"
[[ ! -e "$S/armed" && ! -e "$BU" && ! -L "$R/etc/systemd/system/multi-user.target.wants/vps-forge-deadman-boot.service" ]] \
  && ok "disarm removes the boot unit and its marker" || bad "boot unit or marker survived disarm"

bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "re-arm failed"
echo "PasswordAuthentication no" > "$R/etc/ssh/sshd_config.d/00-test.conf"
bash "$DEADMAN" restore >/dev/null 2>&1 || bad "restore after arm failed"   # what the timer runs
[[ ! -e "$S/armed" && ! -e "$BU" ]] && ok "restore removes the boot unit (no second rollback at boot)" || bad "boot unit survived restore"
out=$(bash "$DEADMAN" disarm 2>&1); rc=$?
[[ $rc == 3 && "$out" == *"ROLLED BACK"* ]] && ok "disarm after the rollback fired: exit 3, ROLLED BACK" || bad "disarm after rollback: rc=$rc out=$out"
out=$(bash "$DEADMAN" disarm 2>&1); rc=$?
[[ $rc == 3 ]] && ok "disarm keeps reporting the rollback until the next arm" || bad "second disarm after rollback: rc=$rc"
out=$(bash "$DEADMAN" extend 10 2>&1); rc=$?
[[ $rc == 3 && "$out" == *"ROLLED BACK"* ]] && ok "extend after the rollback fired: exit 3, ROLLED BACK" || bad "extend after rollback: rc=$rc out=$out"
out=$(bash "$DEADMAN" status 2>&1)
[[ "$out" == *"ROLLED BACK since the last arm"* ]] && ok "status shows the rollback" || bad "status does not show the rollback"
echo 1 > "$S/restored-at"   # boot-time restore with the clock far behind (before NTP sync)
bash "$DEADMAN" disarm >/dev/null 2>&1; [[ $? == 3 ]] && ok "disarm reports the rollback even with clock skew" || bad "clock skew hides the rollback"
bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm after a rollback failed"
bash "$DEADMAN" disarm >/dev/null 2>&1 && ok "a new arm clears the old rollback" || bad "disarm after a fresh arm failed"
out=$(bash "$DEADMAN" disarm 2>&1); rc=$?
[[ $rc == 0 && "$out" == *"not armed"* ]] && ok "disarm when not armed: exit 0" || bad "disarm not armed: rc=$rc out=$out"
bash "$DEADMAN" extend 10 >/dev/null 2>&1 && bad "extend accepted while not armed" || ok "extend refused while not armed"

# fail2ban: the client address is recorded at arm (validated) and read back by restore.
bash "$DEADMAN" arm 5 --ip '1.2.3.4;id' >/dev/null 2>&1 && bad "arm accepted a bogus --ip" || ok "arm rejects a bogus --ip"
[[ ! -f "$S/armed-at" ]] && ok "a rejected arm leaves nothing armed" || bad "rejected arm left armed-at behind"
bash "$DEADMAN" arm 5 --ip 203.0.113.7 >/dev/null 2>&1 || bad "arm --ip failed"
[[ "$(cat "$S/latest/unban-ip" 2>/dev/null)" == 203.0.113.7 ]] && ok "arm --ip records the address" || bad "unban-ip not recorded"
out=$(bash "$DEADMAN" restore 2>&1)
[[ "$out" == *"unban skipped for: 203.0.113.7"* ]] && ok "restore picks up the recorded address" || bad "restore did not read unban-ip: $out"
bash "$DEADMAN" disarm >/dev/null 2>&1; [[ $? == 3 ]] || bad "disarm after the --ip rollback did not exit 3"
SSH_CLIENT="198.51.100.9 50000 22" bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm with SSH_CLIENT failed"
[[ "$(cat "$S/latest/unban-ip" 2>/dev/null)" == 198.51.100.9 ]] && ok "arm takes the address from SSH_CLIENT" || bad "SSH_CLIENT address not recorded"
bash "$DEADMAN" disarm >/dev/null 2>&1 || bad "final disarm failed"

# A restore that cannot move the current config aside must say so and exit non-zero, not
# drop the snapshot copy inside the old directory and report "restored". A regular file
# where the rolled-back-<ts> directory goes makes the move aside fail; a date shim pins <ts>.
bash "$DEADMAN" snapshot >/dev/null || bad "snapshot before the failing restore"
echo "PasswordAuthentication maybe" > "$R/etc/ssh/sshd_config.d/00-test.conf"
shim=$(mktemp -d); real_date=$(command -v date)
printf '#!/bin/sh\n[ "$1" = "+%%Y%%m%%d-%%H%%M%%S" ] && { echo 20000101-000000; exit 0; }\nexec %s "$@"\n' "$real_date" > "$shim/date"
chmod +x "$shim/date"
: > "$S/latest/rolled-back-20000101-000000"
out=$(PATH="$shim:$PATH" bash "$DEADMAN" restore 2>&1); rc=$?
rm -rf "$shim"
[[ $rc != 0 && "$out" == *"NOT restored"* ]] && ok "restore reports a failed swap and exits non-zero" || bad "failed swap: rc=$rc out=$out"
grep -qx 'deadman: restored /etc/ssh' <<<"$out" && bad "a failed swap was logged as restored" || ok "a failed swap is not logged as restored"
[[ ! -e "$R/etc/ssh/ssh.vps-forge-new" && ! -e "$R/etc/ssh.vps-forge-new" ]] && grep -q maybe "$R/etc/ssh/sshd_config.d/00-test.conf" \
  && ok "a failed swap leaves the current config in place, nothing nested" || bad "failed swap left a nested or half-swapped /etc/ssh"
out=$(bash "$DEADMAN" status 2>&1)
[[ "$out" == *"PARTIAL: NOT restored: /etc/ssh"* ]] && ok "status reports the partial rollback" || bad "status hides the partial rollback: $out"
bash "$DEADMAN" arm 5 >/dev/null 2>&1 && [[ ! -e "$S/restore-partial" ]] && ok "a new arm clears the partial marker" || bad "partial marker survived arm"
bash "$DEADMAN" disarm >/dev/null 2>&1 || bad "disarm after the partial-rollback test failed"


# Paths absent at arm and created in the window must not survive the rollback (a new
# /etc/nftables.conf with a drop policy, an iptables rules dir, a mask symlink on ssh.service).
bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm before the absent-path test failed"
A=$(cat "$S/armed-snapshot" 2>/dev/null)
grep -qxF etc/nftables.conf "$A/absent" 2>/dev/null && ok "arm records the paths that do not exist yet" || bad "absent list missing etc/nftables.conf"
echo 'table inet vfdrop { chain input { type filter hook input priority 0; policy drop; } }' > "$R/etc/nftables.conf"
mkdir -p "$R/etc/iptables"; echo '*filter' > "$R/etc/iptables/rules.v4"
mkdir -p "$R/etc/systemd/system"; ln -s /dev/null "$R/etc/systemd/system/ssh.service"
echo "x ALL=(ALL) NOPASSWD:ALL" > "$R/etc/sudoers.d/x"
bash "$DEADMAN" restore >/dev/null 2>&1 || bad "restore in the absent-path test failed"
[[ ! -e "$R/etc/nftables.conf" && ! -e "$R/etc/iptables" && ! -L "$R/etc/systemd/system/ssh.service" && ! -e "$R/etc/sudoers.d/x" ]] \
  && ok "files created after arm are removed by the rollback" || bad "a file created after arm survived the rollback"
rb=$(find "$A" -maxdepth 1 -name 'rolled-back-*' | head -n 1)
[[ -n "$rb" && -f "$rb/etc/nftables.conf" && -L "$rb/etc/systemd/system/ssh.service" ]] \
  && ok "removed files are kept in the rolled-back dir" || bad "removed files not kept in $rb"
bash "$DEADMAN" disarm >/dev/null 2>&1; [[ $? == 3 ]] || bad "disarm after the absent-path rollback did not exit 3"

# A snapshot from before the absent list must not remove paths that a newer PATHS added.
bash "$DEADMAN" snapshot >/dev/null 2>&1 || bad "snapshot for the old-format test failed"
rm -f "$S/latest/absent"
mkdir -p "$R/etc/pam.d"; echo "auth required pam_unix.so" > "$R/etc/pam.d/common-auth"
bash "$DEADMAN" restore "$(readlink -f "$S/latest")" >/dev/null 2>&1
[[ -f "$R/etc/pam.d/common-auth" ]] && ok "an old-format snapshot leaves newly listed paths alone" || bad "old-format snapshot removed /etc/pam.d/common-auth"

# Snapshots taken in the same second get distinct dirs; rotation keeps the armed snapshot, and
# restore without DIR rolls back to it rather than to the newest snapshot.
shim=$(mktemp -d)
printf '#!/bin/sh\n[ "$1" = "+%%Y%%m%%d-%%H%%M%%S" ] && { echo 20300101-000000; exit 0; }\nexec %s "$@"\n' "$real_date" > "$shim/date"
chmod +x "$shim/date"
echo "PasswordAuthentication yes" > "$R/etc/ssh/sshd_config.d/00-test.conf"
PATH="$shim:$PATH" bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm with a pinned clock failed"
A=$(cat "$S/armed-snapshot" 2>/dev/null)
echo "PasswordAuthentication no" > "$R/etc/ssh/sshd_config.d/00-test.conf"
PATH="$shim:$PATH" bash "$DEADMAN" snapshot >/dev/null 2>&1 || bad "same-second snapshot failed"
[[ -n "$A" && "$(readlink -f "$S/latest")" != "$A" ]] && tar -tf "$A/snapshot.tar" >/dev/null 2>&1 \
  && ok "a snapshot in the same second gets its own dir" || bad "same-second snapshot overwrote the armed one"
for _ in $(seq 12); do bash "$DEADMAN" snapshot >/dev/null 2>&1; done
rm -rf "$shim"
[[ -d "$A" ]] && ok "rotation keeps the armed snapshot" || bad "rotation deleted the armed snapshot"
[[ $(find "$S" -mindepth 1 -maxdepth 1 -type d -name '20*' | wc -l) -le 11 ]] && ok "rotation still prunes old snapshots" || bad "rotation pruned nothing"
bash "$DEADMAN" restore >/dev/null 2>&1 || bad "restore without DIR while armed failed"
grep -q yes "$R/etc/ssh/sshd_config.d/00-test.conf" && ok "restore without DIR uses the armed snapshot" || bad "restore without DIR used the latest snapshot"
bash "$DEADMAN" disarm >/dev/null 2>&1

# The timer and the boot unit run 'restore --armed DIR': it acts only while DIR is the armed snapshot.
bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm before the identity test failed"
A=$(cat "$S/armed-snapshot" 2>/dev/null)
echo "PasswordAuthentication no" > "$R/etc/ssh/sshd_config.d/00-test.conf"
bash "$DEADMAN" restore --armed "$S/20000101-000000-old" >/dev/null 2>&1 || bad "stale restore --armed exited non-zero"
grep -q no "$R/etc/ssh/sshd_config.d/00-test.conf" && [[ -f "$S/armed" && "$(cat "$S/armed-snapshot")" == "$A" ]] \
  && ok "a restore for another arm's snapshot changes nothing" || bad "a stale restore --armed touched the current arm"
bash "$DEADMAN" disarm >/dev/null 2>&1 || bad "disarm in the identity test failed"
bash "$DEADMAN" restore --armed "$A" >/dev/null 2>&1
grep -q no "$R/etc/ssh/sshd_config.d/00-test.conf" && [[ ! -f "$S/restored-at" ]] \
  && ok "the timer's restore after a disarm changes nothing" || bad "restore --armed ran after disarm"
bash "$DEADMAN" arm 5 >/dev/null 2>&1 || bad "arm before restore --armed failed"
A=$(cat "$S/armed-snapshot" 2>/dev/null)
echo "PasswordAuthentication maybe" > "$R/etc/ssh/sshd_config.d/00-test.conf"
bash "$DEADMAN" restore --armed "$A" >/dev/null 2>&1 || bad "restore --armed for the armed snapshot failed"
grep -q no "$R/etc/ssh/sshd_config.d/00-test.conf" && [[ ! -e "$S/armed-snapshot" ]] \
  && ok "restore --armed rolls back the armed snapshot and ends the arm" || bad "restore --armed did not roll back"
bash "$DEADMAN" disarm >/dev/null 2>&1

# A boot-time rollback still pending (the reboot protection marker of an older arm) blocks arm.
echo "$A" > "$S/armed"
out=$(bash "$DEADMAN" arm 5 2>&1); rc=$?
[[ $rc != 0 && "$out" == *"has not run yet"* ]] && ok "arm refused while a boot-time rollback is pending" || bad "arm with a pending boot rollback: rc=$rc out=$out"
rm -f "$S/armed"

# client-ip: also from a parent process, which is how it works under sudo (sudo drops SSH_CLIENT).
out=$(SSH_CLIENT="198.51.100.9 50000 22" bash "$DEADMAN" client-ip 2>&1)
[[ "$out" == 198.51.100.9 ]] && ok "client-ip prints SSH_CLIENT's address" || bad "client-ip: $out"
out=$(SSH_CONNECTION="2001:db8::5 50000 2001:db8::1 22" bash -c 'env -u SSH_CLIENT -u SSH_CONNECTION bash "$1" client-ip; :' _ "$DEADMAN" 2>&1)
[[ "$out" == 2001:db8::5 ]] && ok "client-ip finds the address in a parent process" || bad "client-ip via parent: $out"
out=$(SSH_CLIENT="999.1.1.1 50000 22" bash "$DEADMAN" client-ip 2>/dev/null); rc=$?
[[ $rc == 1 && -z "$out" ]] && ok "client-ip rejects an address that is not an IP literal" || bad "client-ip printed '$out' rc=$rc"
if [[ -z "${SSH_CLIENT:-}${SSH_CONNECTION:-}" ]]; then
  out=$(bash "$DEADMAN" client-ip 2>&1); rc=$?
  [[ $rc == 1 && "$out" == *"no SSH client"* ]] && ok "client-ip outside SSH: exit 1 with a message" || bad "client-ip outside SSH: rc=$rc out=$out"
else
  note "client-ip outside SSH (this test runs under SSH)"
fi
for v in ::1 ::ffff:192.0.2.1 2001:db8::1; do
  bash "$DEADMAN" arm 5 --ip "$v" >/dev/null 2>&1 && bash "$DEADMAN" disarm >/dev/null 2>&1 || bad "arm --ip $v rejected"
done
for v in 1.2.3.256 1:2 2001:db8:::1 12345::1 1.2.3; do
  bash "$DEADMAN" arm 5 --ip "$v" >/dev/null 2>&1 && { bad "arm --ip $v accepted"; bash "$DEADMAN" disarm >/dev/null 2>&1; }
done
ok "--ip accepts IPv4/IPv6 literals only"

# run: arms, passes arguments and the exit status through, stays armed (real units: deadman-external.sh)
out=$(bash "$DEADMAN" run -- sh -c 'printf "%s|" "$@"; exit 42' x 'a b' '$HOME' 2>/dev/null); rc=$?
[[ $rc == 42 && "$out" == 'a b|$HOME|' ]] && ok "run passes arguments and the exit status through" || bad "run: rc=$rc out=$out"
out=$(bash "$DEADMAN" run -- true 2>&1); rc=$?
[[ $rc == 0 && "$out" == *"already armed"* && "$out" == *"Still ARMED"* ]] && ok "a second run uses the armed snapshot and does not disarm" || bad "second run: rc=$rc out=$out"
bash "$DEADMAN" run -- bash "$DEADMAN" disarm >/dev/null 2>&1 && bad "disarm inside run accepted" || ok "disarm inside run refused"
bash "$DEADMAN" disarm >/dev/null 2>&1 || bad "disarm after run"
marker="$R/must-not-exist"
bash "$DEADMAN" run touch "$marker" >/dev/null 2>&1; bash "$DEADMAN" run --minutes 0 -- touch "$marker" >/dev/null 2>&1
[[ ! -e "$marker" ]] && ok "bad usage never starts the command" || bad "the command ran despite bad usage"

finish
