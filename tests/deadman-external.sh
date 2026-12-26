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
podman run -d --name "$C" --systemd=always --privileged --tmpfs /var/lib/docker -v "$PWD:/src:ro" "$IMAGE" >/dev/null || { bad "podman run"; finish; }
booted || { bad "systemd did not come up"; finish; }
x 'export DEBIAN_FRONTEND=noninteractive; apt-get update -qq >/dev/null && apt-get install -y -qq --no-install-recommends sudo nftables iptables openssh-client docker.io ufw >/dev/null 2>&1' </dev/null || { bad "apt-get install"; finish; }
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
  nft_conf 'tcp dport 22 accept;' "$flush"; q 'systemctl enable nftables; systemctl restart nftables docker'
  login || bad "$name: no login with the good rules"
  q 'vps-forge-deadman arm 5'; nft_conf '' "$flush"
  q 'nft delete table inet vf; nft -f /etc/nftables.conf'; locked "$name"
  q 'vps-forge-deadman restore' && ok "$name: restore exits 0" || bad "$name: restore failed"
  back "$name"
  q 'iptables -t nat -S DOCKER' && ok "$name: Docker's rules are present" || bad "$name: Docker's rules are gone"
done
q 'systemctl disable --now nftables docker docker.socket; nft flush ruleset; rm /etc/nftables.conf'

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
  podman exec "$C" vps-forge-deadman restore >/dev/null 2>&1 & podman exec "$C" vps-forge-deadman extend 7 >/dev/null 2>&1 &
  podman exec "$C" vps-forge-deadman disarm >/dev/null 2>&1; rc=$?; wait
  if q 'test -e /etc/ssh/sshd_config.d/40-race.conf'; then kept=1; else kept=0; fi
  # "changes kept" may only be reported when no restore ran before it; a later manual restore still wins
  [[ $rc == 3 && $kept == 1 ]] && wrong=1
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
