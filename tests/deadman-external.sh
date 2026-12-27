#!/usr/bin/env bash
# deadman.sh judged from outside: every login comes from a separate network namespace, so it
# passes the firewall like a real client. (Loopback proves nothing: ufw always accepts it.)
# Covers nftables and Docker, live iptables changes, services that fail to come back, a power
# loss in the middle of a rollback, and `run`. Throwaway privileged podman container, ~3 min.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
# shellcheck source=tests/lib.sh
. tests/lib.sh
IMAGE=${VPS_FORGE_SYSTEMD_IMAGE:-localhost/u24sd}
if ! systemd_image "$IMAGE"; then note "deadman-external needs podman"; exit 0; fi

C=vf-external-$$
trap 'podman rm -f -t 0 "$C" >/dev/null 2>&1' EXIT
x() { podman exec -i "$C" bash -c "$1"; }
q() { x "$1" >/dev/null 2>&1 </dev/null; }
D=/var/lib/vps-forge/deadman
CLIENT='ip netns exec client ssh -i /root/k -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=3 tester@10.9.9.1'
login() { q "$CLIENT 'sudo -n true'"; }
locked() { login && bad "$1: the change did not lock SSH out (test is not meaningful)"; }
back() { login && ok "$1: external login and sudo work again" || bad "$1: STILL LOCKED OUT: $(x 'nft list ruleset | head -40; journalctl -t vps-forge-deadman --no-pager | tail -15' 2>&1)"; }
network() { # the client namespace; gone after a container restart
  x 'ip netns add client && ip link add srv type veth peer name cli netns client && ip addr add 10.9.9.1/24 dev srv && ip link set srv up \
     && ip -n client addr add 10.9.9.2/24 dev cli && ip -n client link set cli up' || bad "client namespace"
}
booted() {
  local i
  for ((i = 0; i < 60; i++)); do
    [[ "$(podman exec "$C" systemctl is-system-running 2>/dev/null)" =~ ^(running|degraded)$ ]] && return 0; sleep 1
  done; return 1
}
wait_rolled_back() {
  local i
  for ((i = 0; i < $1; i += 2)); do
    [[ "$(x 'vps-forge-deadman status' 2>/dev/null </dev/null)" == *$'\nROLLED BACK'* ]] \
      && ! q 'systemctl is-active --quiet vps-forge-deadman.service vps-forge-deadman-boot.service' && return 0
    sleep 2
  done; return 1
}

step "start $IMAGE"
podman run -d --name "$C" --systemd=always --privileged --tmpfs /var/lib/docker --tmpfs /var/lib/containerd -v "$PWD:/src:ro" "$IMAGE" >/dev/null || { bad "podman run"; finish; }
booted || { bad "systemd did not come up"; finish; }
x 'export DEBIAN_FRONTEND=noninteractive; apt-get update -qq >/dev/null && apt-get install -y -qq --no-install-recommends sudo nftables iptables openssh-client docker.io ufw >/dev/null 2>&1
   command -v docker >/dev/null || apt-get install -y -qq --no-install-recommends docker-cli >/dev/null 2>&1' </dev/null || { bad "apt-get install"; finish; }
x 'install -m 755 /src/skills/vps-forge/scripts/deadman.sh /usr/local/sbin/vps-forge-deadman
   useradd -m -s /bin/bash tester && usermod -p "*" tester && echo "tester ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/tester && chmod 440 /etc/sudoers.d/tester
   ssh-keygen -q -t ed25519 -N "" -f /root/k && install -d -m 700 -o tester -g tester ~tester/.ssh && install -m 600 -o tester -g tester /root/k.pub ~tester/.ssh/authorized_keys' </dev/null || bad "setup"
q 'systemctl enable --now docker'
network
login || { bad "no external login before the tests: $(x "$CLIENT true" 2>&1 </dev/null)"; finish; }

nft_conf() { # extra-rule [flush]
  printf '%stable inet vf {\n chain input { type filter hook input priority 0; policy drop; ct state established,related accept; iif lo accept; %s }\n}\n' "${2:+flush ruleset
}" "$1" | x 'cat > /etc/nftables.conf'
}

step "a live iptables policy, changed by 'run', undone by the real timer"
x 'vps-forge-deadman run --minutes 1 -- iptables -P INPUT DROP' </dev/null >/dev/null 2>&1; rc=$?
[[ $rc == 0 ]] && ok "run exits 0" || bad "run: rc=$rc"
locked "iptables -P INPUT DROP"
wait_rolled_back 90 && back "iptables -P INPUT DROP" || bad "no rollback within 90 s"

step "nftables with Docker running"
q 'systemctl is-active docker && iptables -t nat -S DOCKER' && ok "Docker runs and has its rules" || bad "docker is not running: $(x 'journalctl -u docker --no-pager | tail -5' 2>&1 </dev/null)"
for flush in "" flush; do
  name="nftables + Docker${flush:+ (flush ruleset)}"
  nft_conf 'tcp dport 22 accept;' "$flush"; q 'systemctl enable nftables; systemctl reset-failed docker nftables; systemctl restart nftables docker'
  login || bad "$name: no login with the good rules"
  q 'vps-forge-deadman arm 5'; nft_conf '' "$flush"
  q 'nft delete table inet vf; nft -f /etc/nftables.conf'; locked "$name"
  q 'vps-forge-deadman restore' && ok "$name: restore exits 0" || bad "$name: restore failed"
  back "$name"
  q 'iptables -t nat -S DOCKER' && ok "$name: Docker's rules are present" || bad "$name: Docker's rules are gone"
done

step "nftables with Docker: configs that a simple reload gets wrong"
# A published port of a real container, probed from the client namespace: a DOCKER chain that
# merely exists proves nothing. The image is one static file, so nothing is pulled.
x 'apt-get install -y -qq --no-install-recommends busybox-static >/dev/null 2>&1; cd "$(mktemp -d)" && cp /bin/busybox . && tar -c busybox | docker import - vf-web >/dev/null \
   && docker run -d --name web -p 8080-8082:80-82 -p 8080:80/udp vf-web /busybox httpd -f -p 80 -h / >/dev/null' </dev/null || bad "container setup"
published() { q 'ip netns exec client timeout 3 bash -c "exec 3<>/dev/tcp/10.9.9.1/8080"'; }
published && ok "the container's port answers from outside" || bad "published port unreachable before the tests"
base='type filter hook input priority 0; policy accept; ct state established,related accept; tcp dport 22 accept;'
nft_case() { # name, risky command
  login || bad "$1: no login with the good rules"
  q 'vps-forge-deadman arm 5'; q "$2"; locked "$1"
  out=$(x 'vps-forge-deadman restore' 2>&1 </dev/null) || bad "$1: restore failed: $(tail -3 <<<"$out")"
  back "$1"
  published && ok "$1: the published port still answers" || bad "$1: the published port is dead"
}
x "mkdir -p /etc/nftables.d; echo 'include \"/etc/nftables.d/*.nft\"' > /etc/nftables.conf; echo 'table inet vfi { chain input { $base }; }' > /etc/nftables.d/a.nft" </dev/null
q 'systemctl restart nftables'
nft_case "drop inserted live, tables come from an include" 'nft insert rule inet vfi input tcp dport 22 drop'
x "echo 'flush ruleset; table inet vfa { chain input { $base }; }' > /etc/nftables.conf" </dev/null; q 'nft delete table inet vfi; nft -f /etc/nftables.conf; systemctl reset-failed docker; systemctl restart docker; docker start web'; sleep 2
nft_case "second table on the same line" 'echo "table inet vfa { }; table inet vfb { chain input { type filter hook input priority 0; tcp dport 22 drop; }; }" > /etc/nftables.conf; nft -f /etc/nftables.conf'
# namespaces forbidden: only the tables saved at arm can tell what belongs there
q 'printf "#!/bin/sh\nexit 1\n" > /usr/local/sbin/unshare; chmod 755 /usr/local/sbin/unshare; mv /etc/nftables.conf /root/nft.keep; echo "include \"/etc/nftables.d/*.nft\"" > /etc/nftables.conf; nft delete table inet vfa; nft -f /etc/nftables.conf'
nft_case "drop inserted live, include only, no namespaces" 'nft insert rule inet vfi input tcp dport 22 drop'
q 'nft list table inet vfi | grep "dport 22 drop"' && bad "the inserted rule is still there" || ok "the inserted rule is gone"
q 'rm /usr/local/sbin/unshare; mv /root/nft.keep /etc/nftables.conf; nft delete table inet vfi; sed "s/^flush ruleset;//" /etc/nftables.conf | nft -f -'
# a table that a comment merely mentions
q 'nft "table inet other { set keep { type ipv4_addr; elements = { 192.0.2.7 }; }; }"; cp /etc/nftables.conf /root/nft.keep; echo "table inet vfc { chain c { counter comment \"service table inet other\"; }; }" >> /etc/nftables.conf; tail -n 1 /etc/nftables.conf | nft -f -'
q 'nft list table inet other && nft list table inet vfc && iptables -t nat -S DOCKER | grep "dport 8081"' || bad "setup of the comment case"
nft_case "a comment that names another table" 'nft insert rule inet vfa input tcp dport 22 drop'
q 'nft list table inet other | grep 192.0.2.7' && ok "the table named in a comment is untouched" || bad "a table named only in a comment was deleted"
q 'mv /root/nft.keep /etc/nftables.conf; nft delete table inet other; nft delete table inet vfc'
q 'vps-forge-deadman arm 5'; q 'iptables -t nat -D DOCKER $(iptables -t nat -S DOCKER | grep "^-A" | grep -n "dport 8081" | cut -d: -f1)' || bad "cannot delete the rule for 8081"
q 'vps-forge-deadman restore'; q 'iptables -t nat -S DOCKER | grep "dport 8081"' && ok "one lost port of a published range is noticed" || bad "port 8081 of the range stays dead"
published || sleep 2
nft_case "Docker's NAT rules emptied" 'iptables -t nat -F DOCKER; iptables -P INPUT DROP; nft insert rule inet vfa input tcp dport 22 drop'
# a snapshot in the 1.2.0 format does not say whether Docker had rules
q 'vps-forge-deadman arm 5; sed -i /docker_rules/d /var/lib/vps-forge/deadman/latest/meta; rm -f /var/lib/vps-forge/deadman/latest/ip*tables; nft flush ruleset; vps-forge-deadman restore'
published && ok "snapshot from 1.2.0: the published port answers after the restore" || bad "snapshot from 1.2.0: the published port is dead"

step "ufw and nftables active together"
q 'ufw allow 22/tcp; ufw --force enable'
nft_case "ufw + nftables" 'nft insert rule inet vfa input tcp dport 22 drop'
q 'ufw status | grep -q "Status: active" && iptables -S ufw-user-input | grep -q "dport 22"' && ok "ufw is active with its rule" || bad "ufw lost its rules"
q 'ufw --force reset; ufw --force disable; docker rm -f web; systemctl disable --now nftables docker docker.socket; nft flush ruleset; rm -rf /etc/nftables.conf /etc/nftables.d'

step "a chain that INPUT jumped to is gone"
q 'iptables -N ts-input; iptables -A INPUT -j ts-input; vps-forge-deadman arm 5; iptables -D INPUT -j ts-input; iptables -X ts-input; iptables -P INPUT DROP'; locked "missing chain"
q 'vps-forge-deadman restore'; back "missing chain"

step "a new blocking table that no config declares is named"
q 'vps-forge-deadman arm 5; nft "table inet vflive { chain input { type filter hook input priority 0; tcp dport 22 drop; }; }"'
out=$(x 'vps-forge-deadman restore' 2>&1 </dev/null); rc=$?
[[ $rc != 0 && "$out" == *"inet vflive"* ]] && ok "PARTIAL names the table" || bad "live table: rc=$rc $(tail -3 <<<"$out")"
q 'nft delete table inet vflive'
q 'vps-forge-deadman arm 5; nft "table inet filter { chain input { type filter hook input priority 0; tcp dport 22 drop; }; }"'
out=$(x 'vps-forge-deadman restore' 2>&1 </dev/null); rc=$?
[[ $rc != 0 && "$out" == *"inet filter"* ]] && ok "'inet filter' is not taken for a table of iptables" || bad "inet filter: rc=$rc $(tail -3 <<<"$out")"
q 'nft delete table inet filter'

step "steps of the rollback that fail are reported"
fake() { x "printf '#!/bin/bash\n%s\n' '$2' > /usr/local/sbin/$1; chmod 755 /usr/local/sbin/$1" </dev/null; }
q 'systemctl disable nftables; vps-forge-deadman arm 5; systemctl mask nftables'
fake systemctl '[[ $1 == unmask ]] && exit 1; exec /usr/bin/systemctl "$@"'
out=$(x 'vps-forge-deadman restore' 2>&1 </dev/null); rc=$?; q 'rm /usr/local/sbin/systemctl; systemctl unmask nftables'
[[ $rc != 0 && "$out" == *"could not set nftables.service back to disabled"* ]] && ok "failed unmask: PARTIAL" || bad "failed unmask: rc=$rc $(tail -3 <<<"$out")"
q 'systemctl disable nftables; vps-forge-deadman arm 5; systemctl mask --runtime nftables; vps-forge-deadman restore'
[[ "$(x 'systemctl is-enabled nftables' 2>/dev/null </dev/null)" == disabled ]] && ok "a runtime mask is undone" || bad "a runtime mask stays"
fake fail2ban-client '[[ $1 == ping ]]'
q 'systemd-run --unit=fail2ban sleep 600; vps-forge-deadman arm 5 --ip 192.0.2.9'
out=$(x 'vps-forge-deadman restore' 2>&1 </dev/null); rc=$?; q 'systemctl stop fail2ban; rm /usr/local/sbin/fail2ban-client'
[[ $rc != 0 && "$out" == *"192.0.2.9 may still be banned"* ]] && ok "failed unban: PARTIAL" || bad "failed unban: rc=$rc $(tail -3 <<<"$out")"

step "restore by hand: the session drops in the middle"
q 'vps-forge-deadman arm 5; echo "MaxAuthTries 5" > /etc/ssh/sshd_config.d/40-drop.conf'
fake visudo 'sleep 5; exec /usr/sbin/visudo "$@"'
x "timeout 2 $CLIENT 'sudo vps-forge-deadman restore'" </dev/null >/dev/null 2>&1
q 'systemctl is-active vps-forge-deadman-restore' && ok "the rollback goes on without its session" || bad "the rollback died with its session"
for i in 1 2 3 4 5 6 7 8 9 10; do q 'systemctl is-active vps-forge-deadman-restore' || break; sleep 2; done
q "rm /usr/local/sbin/visudo; test ! -e /etc/ssh/sshd_config.d/40-drop.conf && test ! -e $D/armed && test ! -s $D/restore-partial && journalctl -t vps-forge-deadman -o cat | tail -1 | grep 'restore complete'" \
  && ok "it ran to its last step" || bad "unfinished: $(x 'journalctl -t vps-forge-deadman -o cat | tail -4' 2>&1 </dev/null)"

step "a service that does not come back is reported"
q 'vps-forge-deadman arm 5; mkdir -p /run/systemd/system/ssh.service.d; printf "[Service]\nExecStart=\nExecStart=/bin/false\n" > /run/systemd/system/ssh.service.d/x.conf'
out=$(x 'vps-forge-deadman restore' 2>&1 </dev/null); rc=$?
[[ $rc != 0 && "$out" == *"ssh did not start"* && "$out" != *"restore complete"* ]] && ok "failed ssh start: exit $rc, PARTIAL" || bad "failed ssh start: rc=$rc $out"
[[ "$(x 'vps-forge-deadman status' 2>&1 </dev/null)" == *"NOT applied: ssh did not start"* ]] && ok "status says so, too" || bad "status hides it"
q 'rm -r /run/systemd/system/ssh.service.d; systemctl daemon-reload; systemctl reset-failed; systemctl restart ssh.socket ssh'

step "ufw: SSH rule missing"
q 'vps-forge-deadman arm 5; ufw --force enable'; locked "ufw enable without an SSH rule"
q 'vps-forge-deadman restore'; back "ufw enable without an SSH rule"

step "run: status, arguments, environment, refusals"
out=$(x 'echo input | vps-forge-deadman run -- bash -c '\''cat; printf "%s|" "$@"; umask; exit 42'\'' x '\''$HOME'\'' %h "a b" ""' 2>/dev/null); rc=$?
[[ $rc == 42 ]] && ok "the command's exit status is returned" || bad "exit status $rc, not 42"
[[ "$out" == $'input\n$HOME|%h|a b||0022' ]] && ok "stdin and arguments arrive unchanged, umask 022" || bad "stdin/arguments: $out"
[[ "$(x 'vps-forge-deadman status' </dev/null)" == ARMED* ]] && ok "a failed command leaves the timer armed" || bad "not armed after a failed command"
for c in 'arm 5' 'run -- true' disarm restore 'extend 9'; do
  out=$(x "vps-forge-deadman run -- vps-forge-deadman $c" 2>&1 </dev/null); [[ $? == 1 && "$out" == *"can't be used inside"* ]] || bad "'$c' inside run: $out"
done; ok "arm, run, disarm, restore and extend are refused inside run"
podman exec "$C" vps-forge-deadman run -- sleep 4 >/dev/null 2>&1 & p=$!
sleep 1.5
out=$(x 'vps-forge-deadman disarm' 2>&1 </dev/null); rc=$?
[[ $rc == 1 && "$out" == *"still going"* ]] && ok "disarm is refused while the command runs" || bad "disarm during run: rc=$rc $out"
q 'vps-forge-deadman run -- true' && bad "a second run was accepted"
wait "$p"; q 'vps-forge-deadman disarm' && ok "disarm works once it has finished" || bad "disarm after run"

step "run: the SSH session drops while the command works"
x "timeout 3 $CLIENT 'sudo vps-forge-deadman run -- bash -c \"for i in 1 2 3 4 5 6; do echo tick; sleep 1; done; echo done > /root/finished\"'" </dev/null >/dev/null 2>&1
sleep 6
q 'test -s /root/finished' && ok "the command finished without its session" || bad "the command died with the session"
q 'vps-forge-deadman disarm'
# without the ignored echo errors of bash: a program that dies when its output is gone
x "timeout 3 $CLIENT 'sudo vps-forge-deadman run -- perl -e \"\\$|=1; for (1..6) { print qq(x) or die; sleep 1 } open F, q(>/root/finished2); print F 1\"'" </dev/null >/dev/null 2>&1
sleep 6
q 'test -s /root/finished2' && ok "a command that checks its output survives, too" || bad "lost output killed the command"
q 'vps-forge-deadman disarm'
x "(echo 'touch /root/half'; sleep 30; echo 'touch /root/whole') | timeout 3 $CLIENT 'sudo vps-forge-deadman run -- bash -s'" </dev/null >/dev/null 2>&1
sleep 2
q 'test ! -e /root/half' && ok "half a script (session dropped while sending) is not run" || bad "a truncated script was run"
q 'vps-forge-deadman disarm'
[[ "$(printf 'echo one\necho two\n' | x 'vps-forge-deadman run -- bash -s' 2>/dev/null)" == $'one\ntwo' ]] && ok "a complete script on stdin runs" || bad "script on stdin"
[[ "$(printf 'echo $1\necho two\n' | x 'vps-forge-deadman run -- bash -se -- arg' 2>/dev/null)" == $'arg\ntwo' ]] && ok "bash -se -- arg reads the script first" || bad "bash -se -- arg"
out=$(printf 'touch /root/cut\n' | x 'vps-forge-deadman run --stdin-size 40 -- bash -s 2>&1'); rc=$?
[[ $rc == 1 && "$out" == *"stdin has 16 bytes, not 40"* ]] && q 'test ! -e /root/cut' && ok "--stdin-size refuses a script that was cut off" || bad "--stdin-size: rc=$rc $out"
printf 'touch /root/uncut\n' | x 'vps-forge-deadman run --stdin-size 18 -- bash -s' >/dev/null 2>&1; q 'test -e /root/uncut' && ok "--stdin-size accepts the right size" || bad "--stdin-size with the right size"
q 'for i in 1 2 3 4 5 6 7 8; do vps-forge-deadman run -- true || exit 1; done' && ok "8 runs in a row" || bad "back-to-back runs interfere"
q 'vps-forge-deadman disarm'; q 'test -z "$(ls -A /run/vps-forge-deadman)"' && ok "no arguments left on disk" || bad "leftovers in /run/vps-forge-deadman"

step "run: a rollback stops a command that keeps rewriting the config"
podman exec "$C" vps-forge-deadman run -- bash -c 'trap "" TERM
  setsid bash -c "trap \"\" TERM; while :; do echo AllowUsers nobody > /etc/ssh/sshd_config.d/00-vf.conf; sleep 0.1; done" &
  while :; do systemctl restart ssh; sleep 1; done' >/dev/null 2>&1 & p=$!
sleep 3; locked "AllowUsers nobody"
q 'vps-forge-deadman restore' && ok "restore exits 0" || bad "restore during run failed"
wait "$p"; rc=$?; [[ $rc == 3 ]] && ok "run reports the rollback (exit 3)" || bad "run after a rollback: rc=$rc"
sleep 1; q 'test ! -e /etc/ssh/sshd_config.d/00-vf.conf' && ! q 'pgrep -f "echo AllowUser[s]"' && ok "no process is left, the file stays gone" || bad "the command outlived the rollback"
back "AllowUsers nobody"

step "races: restore, extend and disarm at the same moment"
wrong=0
for i in 1 2 3 4 5 6; do
  q 'vps-forge-deadman arm 5; echo "MaxAuthTries 5" > /etc/ssh/sshd_config.d/40-race.conf'
  since=$(x 'date +%s.%N' </dev/null)
  podman exec "$C" vps-forge-deadman restore >/dev/null 2>&1 & pr=$!; podman exec "$C" vps-forge-deadman extend 7 >/dev/null 2>&1 &
  podman exec "$C" vps-forge-deadman disarm >/dev/null 2>&1; rc=$?; wait "$pr" || wrong=1; wait
  # exit 0 is only right when the disarm came first in the log
  first=$(x "journalctl -t vps-forge-deadman -o cat --since @$since | grep -m1 -oE '^(disarmed|restoring)'" </dev/null)
  [[ $rc == 0 && $first != disarmed ]] && wrong=1
  if q 'test -e /etc/ssh/sshd_config.d/40-race.conf'; then kept=1; else kept=0; fi
  # "changes kept" may only be reported when no restore ran before it; a later manual restore still wins
  [[ $rc == 3 && $kept == 1 ]] && wrong=1
  [[ $rc == 0 || $rc == 3 ]] || { wrong=1; note "disarm: unexpected exit $rc"; }
  q 'test -e /var/lib/vps-forge/deadman/armed || systemctl is-active --quiet vps-forge-deadman.timer' && wrong=1
  q 'rm -f /etc/ssh/sshd_config.d/40-race.conf'
done
((wrong)) && bad "inconsistent state after a race" || ok "6 races: one consistent outcome, nothing left armed"
back "races"

step "power loss in the middle of the rollback"
q 'vps-forge-deadman arm 5; systemctl enable nftables'; nft_conf ''; q 'nft -f /etc/nftables.conf'; locked "drop policy"
q "sed 's/^  # Paths created AFTER the snapshot.*/  sync; kill -STOP \$\$/' /usr/local/sbin/vps-forge-deadman > $D/cut.sh; grep -q 'kill -STOP' $D/cut.sh" || bad "cannot cut the script"
podman exec -d "$C" bash "$D/cut.sh" restore; sleep 3
podman kill "$C" >/dev/null; podman start "$C" >/dev/null; booted; network
for i in 1 2 3 4 5 6 7 8 9 10; do login && break; sleep 2; done
back "power loss"
q 'test ! -e /etc/nftables.conf' && ok "the boot unit completed the rollback" || bad "nftables.conf survived"
q "test ! -e $D/armed" && ok "no reboot protection left behind" || bad "marker left behind"
finish
