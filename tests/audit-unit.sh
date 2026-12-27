#!/usr/bin/env bash
# Read-only unit and contract tests for audit.sh 1.3 (registry, schema, scoring, caps, share cards).
# Modifies nothing on the host. Invoked by tests/run.sh (make test).
set -euo pipefail
cd "$(dirname "$0")/.."

AUDIT=skills/vps-forge/scripts/audit.sh
SCHEMA=docs/schemas/audit.schema.json
fail=0
ok()  { printf '  ok   %s\n' "$*"; }
bad() { printf '  FAIL %s\n' "$*"; fail=1; }

echo "== audit.sh registry, check docs, and JSON schema"
python3 - "$AUDIT" "$SCHEMA" <<'PY' && ok "registry <-> audit.sh <-> docs/checks/*.md sync and schema valid" || bad "registry/docs/schema sync failed"
import glob, json, os, re, sys
from jsonschema import Draft7Validator

audit_path, schema_path = sys.argv[1], sys.argv[2]
src = open(audit_path, encoding="utf-8").read()

# 1. Parse CHECK_META registry
m = re.search(r"declare -A CHECK_META=\((.*?)\n\)", src, re.S)
assert m, "CHECK_META not found in audit.sh"
registry = {}
for line in m.group(1).splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    em = re.match(r'^\[([a-z0-9_]+\.[a-z0-9_]+)\]="(critical|high|medium|low|info):(F|D|C|-):([01])"$', line)
    assert em, f"invalid CHECK_META entry: {line}"
    cid, sev, cap, guard = em.groups()
    assert cid not in registry, f"duplicate CHECK_META entry: {cid}"
    registry[cid] = (sev, cap, int(guard))

# 2. Extract every check ID emitted anywhere in audit.sh
emitted = set()
# Match pass/warn/fail/info/skip/skip_na/need_root <id> and report <STATUS> <id>
for line in src.splitlines():
    stripped = line.strip()
    if stripped.startswith("#"):
        continue
    for cid in re.findall(r'\b(?:pass|warn|fail|info|skip|skip_na|need_root)\s+([a-z0-9_]+\.[a-z0-9_]+)\b', stripped):
        emitted.add(cid)
    for cid in re.findall(r'\breport\s+(?:PASS|WARN|FAIL|INFO|SKIP)\s+([a-z0-9_]+\.[a-z0-9_]+)\b', stripped):
        emitted.add(cid)

missing_from_reg = sorted(emitted - set(registry))
unused_in_code = sorted(set(registry) - emitted)
assert not missing_from_reg, f"IDs emitted in audit.sh missing from CHECK_META: {missing_from_reg}"
assert not unused_in_code, f"IDs in CHECK_META never emitted by audit.sh: {unused_in_code}"

# 3. Verify docs/checks/<id>.md for all critical and high checks
expected_docs = sorted(cid for cid, (sev, _, _) in registry.items() if sev in ("critical", "high"))
actual_docs = sorted(os.path.basename(p)[:-3] for p in glob.glob("docs/checks/*.md"))
assert expected_docs == actual_docs, f"docs/checks mismatch: missing={sorted(set(expected_docs)-set(actual_docs))}, extra={sorted(set(actual_docs)-set(expected_docs))}"

required_headings = ("## What is checked", "## Why it matters", "## How to fix", "## Exceptions")
for cid in expected_docs:
    p = f"docs/checks/{cid}.md"
    txt = open(p, encoding="utf-8").read()
    assert "\u2014" not in txt, f"{p}: contains em-dash"
    for h in required_headings:
        assert h in txt, f"{p}: missing heading '{h}'"
    assert "../../skills/vps-forge/references/" in txt, f"{p}: missing reference link"
    if cid.startswith(("ssh.", "firewall.")):
        assert "deadman" in txt and "arm" in txt and "disarm" in txt, f"{p}: SSH/firewall fix must include dead-man timer flow"

# 4. Validate JSON schema itself
schema = json.load(open(schema_path, encoding="utf-8"))
Draft7Validator.check_schema(schema)
PY

echo "== audit.sh CLI argument validation"
for bad_args in "--json --share" "--share=yaml" "--profile=unknown" "--no-such-flag"; do
  # shellcheck disable=SC2086
  if bash "$AUDIT" $bad_args >/dev/null 2>&1; then
    bad "expected usage error (exit 2) for: $bad_args"
  else
    rc=$?
    [[ $rc -eq 2 ]] && ok "usage error exit 2 for: $bad_args" || bad "exit $rc (want 2) for: $bad_args"
  fi
done
bash "$AUDIT" --help >/dev/null 2>&1 && ok "--help exits 0" || bad "--help failed"

echo "== audit.sh JSON schema + formula + stubbed behaviour tests"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

validate_json() { # label json_file
  python3 - "$AUDIT" "$SCHEMA" "$2" <<'PY' && ok "$1: valid against audit.schema.json and scoring formula" || bad "$1: schema/formula mismatch"
import json, re, sys
from jsonschema import validate

audit_path, schema_path, json_path = sys.argv[1], sys.argv[2], sys.argv[3]
src = open(audit_path, encoding="utf-8").read()
schema = json.load(open(schema_path, encoding="utf-8"))
data = json.load(open(json_path, encoding="utf-8"))

# Validate against schema
validate(instance=data, schema=schema)

# Parse registry from audit.sh and verify score/grade/caps/severity match spec
m = re.search(r"declare -A CHECK_META=\((.*?)\n\)", src, re.S)
reg = {}
for line in m.group(1).splitlines():
    em = re.match(r'^\s*\[([a-z0-9_]+\.[a-z0-9_]+)\]="(critical|high|medium|low|info):(F|D|C|-):([01])"$', line)
    if em:
        reg[em.group(1)] = (em.group(2), em.group(3), int(em.group(4)))

rank = {"INFO": 0, "PASS": 1, "SKIP": 2, "WARN": 3, "FAIL": 4}
weights = {"critical": 8, "high": 4, "medium": 2, "low": 1, "info": 0}
grank = {"A": 0, "B": 1, "C": 2, "D": 3, "F": 4}

worst = {}
for c in data["checks"]:
    cid = c["id"]
    assert cid in reg, f"unregistered id in output: {cid}"
    assert c["severity"] == reg[cid][0], f"{cid}: severity {c['severity']} != {reg[cid][0]}"
    if cid not in worst or rank[c["status"]] > rank[worst[cid]]:
        worst[cid] = c["status"]

num = den = u_fail = 0
cap_f, cap_d, cap_c = [], [], []
for cid, st in worst.items():
    sev, cap, guard = reg[cid]
    w = weights[sev]
    if st in ("INFO", "SKIP"):
        continue
    if st == "FAIL":
        u_fail += 1
    if w > 0:
        if guard:
            if st in ("WARN", "FAIL"):
                den += 4 * w
        else:
            if st == "PASS":
                num += 4 * w; den += 4 * w
            elif st == "WARN":
                num += w; den += 4 * w
            elif st == "FAIL":
                den += 4 * w
    if st == "FAIL" and cap != "-":
        {"F": cap_f, "D": cap_d, "C": cap_c}[cap].append(cid)

exp_score = (100 * num + den // 2) // den if den > 0 else 0
assert data["score"] == exp_score, f"score {data['score']} != expected {exp_score}"

if exp_score >= 90 and u_fail == 0:
    th = "A"
elif exp_score >= 75:
    th = "B"
elif exp_score >= 60:
    th = "C"
elif exp_score >= 40:
    th = "D"
else:
    th = "F"

if not data["root"]:
    assert data["grade"] == "incomplete", f"non-root grade {data['grade']} != incomplete"
    if cap_f:
        assert data["grade_cap"] == "F" and set(data["grade_cap_by"]) == set(cap_f)
    elif cap_d:
        assert data["grade_cap"] == "D" and set(data["grade_cap_by"]) == set(cap_d)
    else:
        assert data["grade_cap"] is None and data["grade_cap_by"] == []
else:
    unk_crit = data["coverage"]["unknown_critical"]
    if cap_f:
        cap_lvl, cap_by = "F", cap_f
    elif cap_d:
        cap_lvl, cap_by = "D", cap_d
    elif cap_c:
        cap_lvl, cap_by = "C", cap_c
    elif unk_crit > 0 and th == "A":
        cap_lvl, cap_by = "B", data["grade_cap_by"]
    else:
        cap_lvl, cap_by = None, []
    exp_grade = th
    if cap_lvl is not None:
        if grank[cap_lvl] >= grank[exp_grade]:
            exp_grade = cap_lvl
        else:
            cap_lvl, cap_by = None, []
    assert data["grade"] == exp_grade, f"grade {data['grade']} != {exp_grade} (score={exp_score}, th={th}, cap={cap_lvl})"
    assert data["grade_cap"] == cap_lvl, f"grade_cap {data['grade_cap']} != {cap_lvl}"
    assert set(data["grade_cap_by"]) == set(cap_by), f"grade_cap_by {data['grade_cap_by']} != {cap_by}"
PY
}

# Non-root host smoke run
bash "$AUDIT" --json >"$TMP/host.json" || true
validate_json "host --json" "$TMP/host.json"
bash "$AUDIT" --json --provider-firewall --profile=paas >"$TMP/host-pf.json" || true
validate_json "host --provider-firewall --profile=paas" "$TMP/host-pf.json"

# Non-root share card check. As root (CI containers) the grade is a letter instead.
want=incomplete; [[ $EUID -eq 0 ]] && want='[A-F]'
bash "$AUDIT" --share >"$TMP/nr-share.txt" 2>"$TMP/nr-share.err" || true
bash "$AUDIT" --share=md >"$TMP/nr-share.md" 2>"$TMP/nr-share-md.err" || true
if [[ ! -s "$TMP/nr-share.err" && ! -s "$TMP/nr-share-md.err" ]] \
   && grep -q "^Grade: $want\$" "$TMP/nr-share.txt" \
   && grep -q "^- Grade: $want\$" "$TMP/nr-share.md"; then
  ok "--share and --share=md report Grade: $want with empty stderr"
else
  bad "--share output/stderr invalid (want grade $want)"
fi

# Human output: last line hints --share, and critical/high FAIL/WARN prints short doc link
bash "$AUDIT" --no-color >"$TMP/human.txt" || true
if tail -n 1 "$TMP/human.txt" | grep -q -- '--share'; then
  ok "human output last line has --share hint"
else
  bad "human output missing --share hint on last line: $(tail -n 1 "$TMP/human.txt")"
fi

# Stubbed fake-root tests (requires unshare -r, touches nothing on host)
if unshare -r true 2>/dev/null; then
  HOST_USER=$(awk -F: '$3>=1000 && $3!=65534 && $7 !~ /(nologin|false|sync|shutdown|halt)$/{print $1; exit}' /etc/passwd)
  HOST_USER=${HOST_USER:-root}
  STUB="$TMP/stub"
  mkdir -p "$STUB"
  cat > "$STUB/hostname" <<'STUBEOF'
#!/usr/bin/env bash
echo "${STUB_HOSTNAME:-canaryhost99}"
STUBEOF
  cat > "$STUB/find" <<'STUBEOF'
#!/usr/bin/env bash
exit 0
STUBEOF
  cat > "$STUB/sshd" <<'STUBEOF'
#!/usr/bin/env bash
if [[ "$1" == "-t" ]]; then
  if [[ "${STUB_SSHD_MODE:-ok}" == "skip_privsep" ]]; then
    echo "Missing privilege separation directory: /run/sshd" >&2
    exit 255
  fi
  exit 0
fi
cat <<EOF
port ${STUB_SSH_PORT:-22}
permitrootlogin ${STUB_ROOT_LOGIN:-no}
passwordauthentication ${STUB_PW_AUTH:-no}
kbdinteractiveauthentication ${STUB_KBD_AUTH:-no}
usepam yes
authenticationmethods ${STUB_AUTH_METHODS:-publickey}
permitemptypasswords no
pubkeyauthentication yes
maxauthtries 5
x11forwarding no
allowusers ${STUB_ALLOW_USERS:-__HOST_USER__}
kexalgorithms mlkem768x25519-sha256,curve25519-sha256
ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com
macs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com
hostkey /etc/ssh/ssh_host_ed25519_key
EOF
STUBEOF
  cat > "$STUB/ufw" <<'STUBEOF'
#!/usr/bin/env bash
[[ "${STUB_UFW:-active}" == "active" ]] || exit 1
printf 'Status: active\nLogging: on (low)\nDefault: deny (incoming), allow (outgoing), deny (routed)\n\nTo                         Action      From\n--                         ------      ----\n22/tcp                     ALLOW IN    198.51.100.7\n'
STUBEOF
  cat > "$STUB/nft" <<'STUBEOF'
#!/usr/bin/env bash
exit 1
STUBEOF
  cat > "$STUB/iptables" <<'STUBEOF'
#!/usr/bin/env bash
[[ "$*" == "-S DOCKER-USER" ]] || exit 1
printf -- '-N DOCKER-USER\n%s-A DOCKER-USER -j RETURN\n' "${STUB_DU4:-}"
STUBEOF
  cat > "$STUB/ip6tables" <<'STUBEOF'
#!/usr/bin/env bash
[[ "$*" == "-S DOCKER-USER" ]] || exit 1
printf -- '-N DOCKER-USER\n%s-A DOCKER-USER -j RETURN\n' "${STUB_DU6:-}"
STUBEOF
  cat > "$STUB/docker" <<'STUBEOF'
#!/usr/bin/env bash
[[ "${STUB_DOCKER:-0}" == 1 ]] || exit 1
case "$1" in
  info) exit 0 ;;
  ps) if [[ "$*" == *-q* ]]; then printf '%b' "${STUB_DOCKER_Q:-c1\n}"
      elif [[ "$*" == *"{{.Names}} {{.Image}}"* ]]; then printf '%b' "${STUB_DOCKER_NI:-}"
      else printf '%b' "${STUB_DOCKER_PS:-}"; fi ;;
  inspect) printf '%b' "${STUB_DOCKER_INSPECT:-/c1|bridge\n}" ;;
esac
STUBEOF
  cat > "$STUB/dpkg-query" <<'STUBEOF'
#!/usr/bin/env bash
[[ "${STUB_UU:-1}" == 1 ]] && echo 'install ok installed' || exit 1
STUBEOF
  cat > "$STUB/apt-config" <<'STUBEOF'
#!/usr/bin/env bash
case "$*" in
  *"Unattended-Upgrade"*) echo 'APT::Periodic::Unattended-Upgrade "1";' ;;
  *"Update-Package-Lists"*) echo 'APT::Periodic::Update-Package-Lists "1";' ;;
  *"Automatic-Reboot"*) echo 'Unattended-Upgrade::Automatic-Reboot "false";' ;;
esac
STUBEOF
  cat > "$STUB/apt-get" <<'STUBEOF'
#!/usr/bin/env bash
exit 0
STUBEOF
  cat > "$STUB/apt-cache" <<'STUBEOF'
#!/usr/bin/env bash
exit 0
STUBEOF
  cat > "$STUB/systemctl" <<'STUBEOF'
#!/usr/bin/env bash
case "$*" in
  "is-active --quiet fail2ban") exit 0 ;;
  "is-enabled "*) echo enabled ;;
  "list-units --no-legend") exit 0 ;;
  "--failed --no-legend --plain") exit 0 ;;
  "list-timers --no-legend") printf 'Sun 2026-12-27 03:00:00 UTC 5h left n/a n/a custom-backup.timer custom-backup.service\n' ;;
  *) exit 1 ;;
esac
STUBEOF
  cat > "$STUB/fail2ban-client" <<'STUBEOF'
#!/usr/bin/env bash
case "$*" in
  "status sshd") printf 'Status for the jail: sshd\n|- Filter\n|  |- Total failed:\t0\n`- Actions\n   |- Currently banned:\t0\n   |- Total banned:\t0\n' ;;
  "get sshd actions") printf 'The jail sshd has the following actions:\nnftables\n' ;;
  "get sshd action nftables port") echo 'ssh' ;;
  "get sshd action nftables actionstart") echo 'nft add rule inet f2b-table f2b-chain tcp dport { ssh } reject' ;;
  "get sshd ignoreip") printf 'These IP addresses/networks are ignored:\n|- 127.0.0.1/8\n|- ::1\n|- 198.51.100.7\n' ;;
  *) exit 255 ;;
esac
STUBEOF
  chmod +x "$STUB"/*
  sed -i "s/__HOST_USER__/$HOST_USER/g" "$STUB/sshd"

  run_fake_root() { # out_file [extra args...]
    local out=$1; shift
    unshare -r env PATH="$STUB:$PATH" bash "$AUDIT" --json "$@" >"$out" 2>"$out.err" || true
  }
  jget() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2], {"d": d}))' "$1" "$2"; }

  # 1. PermitRootLogin yes + passwords ON -> FAIL, cap F
  STUB_ROOT_LOGIN=yes STUB_PW_AUTH=yes STUB_AUTH_METHODS=any run_fake_root "$TMP/r_pw.json"
  validate_json "root+pw" "$TMP/r_pw.json"
  [[ "$(jget "$TMP/r_pw.json" 'd["grade"]')" == "F" && "$(jget "$TMP/r_pw.json" 'd["grade_cap"]')" == "F" ]] \
    && ok "PermitRootLogin yes + passwords -> grade F (cap F)" \
    || bad "PermitRootLogin yes + passwords: got $(jget "$TMP/r_pw.json" '(d["grade"],d["grade_cap"],d["grade_cap_by"])')"

  # 2. PermitRootLogin yes + passwords OFF -> WARN (not FAIL, not cap F)
  STUB_ROOT_LOGIN=yes STUB_PW_AUTH=no STUB_KBD_AUTH=no STUB_AUTH_METHODS=publickey run_fake_root "$TMP/r_nopw.json"
  validate_json "root-yes-no-pw" "$TMP/r_nopw.json"
  st_rl=$(jget "$TMP/r_nopw.json" '[c["status"] for c in d["checks"] if c["id"]=="ssh.root_login"][0]')
  [[ "$st_rl" == "WARN" && "$(jget "$TMP/r_nopw.json" 'd["grade"]')" != "F" ]] \
    && ok "PermitRootLogin yes without passwords -> ssh.root_login WARN, grade != F" \
    || bad "PermitRootLogin yes without passwords: status=$st_rl grade=$(jget "$TMP/r_nopw.json" 'd["grade"]')"

  # 3. Docker 443->5432/tcp -> exposure.docker_db FAIL, grade F
  STUB_DOCKER=1 STUB_DOCKER_PS='dbproxy|0.0.0.0:443->5432/tcp|postgres:16\n' run_fake_root "$TMP/d443.json"
  validate_json "docker 443->5432" "$TMP/d443.json"
  [[ "$(jget "$TMP/d443.json" 'd["grade"]')" == "F" && "$(jget "$TMP/d443.json" '"exposure.docker_db" in d["grade_cap_by"]')" == "True" ]] \
    && ok "Docker 443->5432 -> exposure.docker_db FAIL, grade F" \
    || bad "Docker 443->5432: $(jget "$TMP/d443.json" '(d["grade"],d["grade_cap_by"])')"

  # 4. Docker 5432->5432/tcp -> exposure.docker_db FAIL, grade F
  STUB_DOCKER=1 STUB_DOCKER_PS='pg|0.0.0.0:5432->5432/tcp|postgres:16\n' run_fake_root "$TMP/d5432.json"
  validate_json "docker 5432->5432" "$TMP/d5432.json"
  [[ "$(jget "$TMP/d5432.json" 'd["grade"]')" == "F" && "$(jget "$TMP/d5432.json" '"exposure.docker_db" in d["grade_cap_by"]')" == "True" ]] \
    && ok "Docker 5432->5432 -> exposure.docker_db FAIL, grade F" \
    || bad "Docker 5432->5432: $(jget "$TMP/d5432.json" '(d["grade"],d["grade_cap_by"])')"

  # 5. Docker game UDP port (25565/udp and 5432/udp) -> NOT F, cap C via exposure.docker
  STUB_DOCKER=1 STUB_DOCKER_PS='mc|0.0.0.0:25565->25565/udp, 0.0.0.0:5432->5432/udp|mc:latest\n' run_fake_root "$TMP/dudp.json"
  validate_json "docker game udp" "$TMP/dudp.json"
  [[ "$(jget "$TMP/dudp.json" 'd["grade"]')" != "F" && "$(jget "$TMP/dudp.json" 'any(c["id"]=="exposure.docker_db" for c in d["checks"])')" == "False" && "$(jget "$TMP/dudp.json" 'any(c["id"]=="exposure.docker" and c["status"]=="FAIL" for c in d["checks"])')" == "True" ]] \
    && ok "Docker game UDP port -> exposure.docker FAIL (not DB, not F)" \
    || bad "Docker game UDP port: $(jget "$TMP/dudp.json" '(d["grade"],d["grade_cap"],d["grade_cap_by"])')"

  # 6. DOCKER-USER non-DROP rule (-j ACCEPT) stays FAIL; DROP rule becomes WARN "not verified"
  STUB_DOCKER=1 STUB_DOCKER_PS='pg|0.0.0.0:5432->5432/tcp|postgres:16\n' STUB_DU4=$'-A DOCKER-USER -s 10.0.0.0/8 -j ACCEPT\n' run_fake_root "$TMP/du_acc.json"
  validate_json "docker-user accept-only" "$TMP/du_acc.json"
  [[ "$(jget "$TMP/du_acc.json" 'd["grade"]')" == "F" ]] \
    && ok "DOCKER-USER ACCEPT-only rule does not count as filtering (stays FAIL/F)" \
    || bad "DOCKER-USER ACCEPT-only downgraded FAIL"

  STUB_DOCKER=1 STUB_DOCKER_PS='pg|0.0.0.0:5432->5432/tcp|postgres:16\n' STUB_DU4=$'-A DOCKER-USER -i eth0 -j DROP\n' run_fake_root "$TMP/du_drop.json"
  validate_json "docker-user drop" "$TMP/du_drop.json"
  [[ "$(jget "$TMP/du_drop.json" 'any(c["id"]=="exposure.docker_db" and c["status"]=="WARN" and "not verified" in c["message"] for c in d["checks"])')" == "True" ]] \
    && ok "DOCKER-USER DROP rule -> WARN explicitly saying filtering is not verified" \
    || bad "DOCKER-USER DROP message/status wrong"

  # 7. Coolify auto-detect (paas profile): root by key PASS, panel ports 8000/6001/6002 not FAIL
  STUB_ROOT_LOGIN=prohibit-password STUB_DOCKER=1 \
    STUB_DOCKER_NI='coolify ghcr.io/coollabsio/coolify:latest\n' \
    STUB_DOCKER_PS='coolify|0.0.0.0:8000->8000/tcp, 0.0.0.0:6001->6001/tcp, 0.0.0.0:6002->6002/tcp|ghcr.io/coollabsio/coolify:latest\ncoolify-proxy|0.0.0.0:80->80/tcp, 0.0.0.0:443->443/tcp|traefik:v3\n' \
    STUB_DOCKER_INSPECT='/coolify|bridge\n/coolify-proxy|bridge\n' \
    run_fake_root "$TMP/paas.json"
  validate_json "coolify paas" "$TMP/paas.json"
  [[ "$(jget "$TMP/paas.json" 'd["profile"]')" == "paas" \
     && "$(jget "$TMP/paas.json" '[c["status"] for c in d["checks"] if c["id"]=="ssh.root_login"][0]')" == "PASS" \
     && "$(jget "$TMP/paas.json" 'any(c["id"]=="exposure.docker" and c["status"]=="FAIL" for c in d["checks"])')" == "False" ]] \
    && ok "Coolify paas auto-detected: root key PASS, panel ports not FAIL" \
    || bad "Coolify paas failed: $(jget "$TMP/paas.json" '(d["profile"],d["grade"],d["grade_cap_by"])')"

  # 8. --provider-firewall declares without verifying and never raises score/grade
  STUB_UFW=off run_fake_root "$TMP/nofw_a.json"
  STUB_UFW=off run_fake_root "$TMP/nofw_b.json" --provider-firewall
  validate_json "provider-firewall" "$TMP/nofw_b.json"
  [[ "$(jget "$TMP/nofw_a.json" 'd["score"]')" == "$(jget "$TMP/nofw_b.json" 'd["score"]')" \
     && "$(jget "$TMP/nofw_a.json" 'd["grade"]')" == "$(jget "$TMP/nofw_b.json" 'd["grade"]')" \
     && "$(jget "$TMP/nofw_b.json" 'd["provider_firewall_declared"]')" == "True" \
     && "$(jget "$TMP/nofw_b.json" 'any(c["id"]=="firewall.provider" and "declared, not verified" in c["message"] for c in d["checks"])')" == "True" ]] \
    && ok "--provider-firewall prints 'declared, not verified' and does not raise score/grade" \
    || bad "--provider-firewall check failed"

  # 9. Unknown critical check on root (ssh.effective SKIP)
  STUB_SSHD_MODE=skip_privsep run_fake_root "$TMP/unk_crit.json"
  validate_json "unknown critical" "$TMP/unk_crit.json"
  [[ "$(jget "$TMP/unk_crit.json" 'd["coverage"]["unknown_critical"] >= 1 and d["grade"] != "A"')" == "True" ]] \
    && ok "unknown critical check on root prevents grade A and marks coverage" \
    || bad "unknown critical check failed"

  # 10. Backups: backups.job and backups.restore are distinct lines
  [[ "$(jget "$TMP/r_nopw.json" 'any(c["id"]=="backups.job" for c in d["checks"]) and any(c["id"]=="backups.restore" and "restore verified: no" in c["message"] for c in d["checks"])')" == "True" ]] \
    && ok "backups.job and backups.restore are distinct checks" \
    || bad "backups.restore missing"

  # 11. Human output prints short doc links for critical/high FAIL/WARN
  STUB_ROOT_LOGIN=yes STUB_PW_AUTH=yes STUB_AUTH_METHODS=any \
    unshare -r env PATH="$STUB:$PATH" bash "$AUDIT" --no-color >"$TMP/human_fail.txt" 2>/dev/null || true
  if grep -q 'https://github.com/mountain-beaver/vps-forge/blob/main/docs/checks/ssh.root_login.md' "$TMP/human_fail.txt"; then
    ok "human output includes short doc link for critical/high FAIL/WARN"
  else
    bad "human output missing short doc link for ssh.root_login"
  fi

  # 12. SSH allowlist matching zero login users -> FAIL, cap F
  STUB_ALLOW_USERS=no_such_user_xyz run_fake_root "$TMP/allow_lockout.json"
  validate_json "allowlist lockout" "$TMP/allow_lockout.json"
  [[ "$(jget "$TMP/allow_lockout.json" 'd["grade"]')" == "F" && "$(jget "$TMP/allow_lockout.json" '"ssh.allowlist" in d["grade_cap_by"]')" == "True" ]] \
    && ok "SSH allowlist with zero valid users -> ssh.allowlist FAIL, grade F" \
    || bad "SSH allowlist lockout failed"

  # 13. --share and --share=md: canaries absent on stdout & stderr, byte-for-byte identical for two causes of Grade F
  STUB_HOSTNAME=canaryhost99 STUB_SSH_PORT=22229 STUB_ALLOW_USERS="$HOST_USER canaryuser77" STUB_DOCKER=1 \
    STUB_DOCKER_PS='canarybox88|203.0.113.249:5432->5432/tcp|postgres:16\n' \
    unshare -r env PATH="$STUB:$PATH" bash "$AUDIT" --share >"$TMP/s1.txt" 2>"$TMP/s1.err" || true
  STUB_HOSTNAME=canaryhost99 STUB_SSH_PORT=22229 STUB_ALLOW_USERS="$HOST_USER canaryuser77" STUB_DOCKER=1 \
    STUB_DOCKER_PS='canarybox88|203.0.113.249:5432->5432/tcp|postgres:16\n' \
    unshare -r env PATH="$STUB:$PATH" bash "$AUDIT" --share=md >"$TMP/s1.md" 2>"$TMP/s1m.err" || true

  STUB_HOSTNAME=canaryhost99 STUB_SSH_PORT=22229 STUB_ALLOW_USERS="$HOST_USER canaryuser77" \
    STUB_ROOT_LOGIN=yes STUB_PW_AUTH=yes STUB_AUTH_METHODS=any STUB_DOCKER=0 \
    unshare -r env PATH="$STUB:$PATH" bash "$AUDIT" --share >"$TMP/s2.txt" 2>"$TMP/s2.err" || true
  STUB_HOSTNAME=canaryhost99 STUB_SSH_PORT=22229 STUB_ALLOW_USERS="$HOST_USER canaryuser77" \
    STUB_ROOT_LOGIN=yes STUB_PW_AUTH=yes STUB_AUTH_METHODS=any STUB_DOCKER=0 \
    unshare -r env PATH="$STUB:$PATH" bash "$AUDIT" --share=md >"$TMP/s2.md" 2>"$TMP/s2m.err" || true

  if [[ ! -s "$TMP/s1.err" && ! -s "$TMP/s1m.err" && ! -s "$TMP/s2.err" && ! -s "$TMP/s2m.err" ]]; then
    ok "share: stderr is empty across both formats and causes"
  else
    bad "share: non-empty stderr"
  fi
  if cmp -s "$TMP/s1.txt" "$TMP/s2.txt" && cmp -s "$TMP/s1.md" "$TMP/s2.md"; then
    ok "share: two different causes of Grade F produce byte-for-byte identical cards"
  else
    bad "share: cards differ between two causes of Grade F"
  fi
  for f in "$TMP/s1.txt" "$TMP/s1.md"; do
    if grep -qiE 'canaryhost99|canaryuser77|canarybox88|203\.0\.113\.249|22229|5432|exposure\.|ssh\.|/100|pass |warn |fail |cap' "$f"; then
      bad "share: leaked forbidden data in $(basename "$f"): $(cat "$f")"
    else
      ok "share: zero leaks in $(basename "$f")"
    fi
  done
else
  echo "  skip fake-root stub tests (unshare -r unavailable)"
fi

echo
if (( fail )); then echo "AUDIT UNIT TESTS FAILED"; exit 1; fi
echo "AUDIT UNIT TESTS PASSED"
