# Changelog

## 1.3.0 (2026-12-26)

### Dead-man switch
- **The rollback restores access with Docker running.** It put `/etc/nftables.conf` (or `/etc/iptables`) back but did not load it while Docker ran, and still printed `restore complete`, so SSH stayed locked. It now replaces every table that the old or the new config declares, includes counted, also when ufw is active, and restarts Docker only when the rules behind its published ports are gone. A new blocking table that no config declares is named and makes the rollback `PARTIAL`.
- **Live iptables changes are undone.** `iptables -P INPUT DROP` changes no file and survived every rollback. The policy and rules of INPUT and OUTPUT are now saved at arm and put back, also when a chain they jumped to no longer exists.
- **ssh starts again after a restart loop.** systemd's start limit could refuse the restored, valid config.
- **A service that does not come back is reported.** A failed ssh, ufw, nftables or iptables step now makes the rollback `PARTIAL` in the log, in `status` and in the exit code.
- **nftables is compared with the snapshot.** The tables that decide about incoming packets are saved at arm. After a rollback each one is compared, replaced by the saved copy if it differs, and named in a `PARTIAL` result if that fails. A new blocking table that no config declares is named, too.
- **`restore` survives a dropped session.** It runs in its own systemd service, because it restarts ssh and the firewall while you watch.
- **A power loss during the rollback no longer skips the rest of it.** The boot unit stays until the last step.
- **`arm` refuses when it can't install the boot-time rollback,** instead of continuing with a warning.
- **`vps-forge-deadman run -- COMMAND`** arms and runs a change in its own systemd service. It survives a dropped SSH session, a rollback stops it before restoring files, and it never disarms. With `--stdin-size BYTES` a script that was cut off on the way is refused.
- All of this is tested with logins from a separate network namespace (`make deadman-external`).

### Documentation
- **A new README.** Install, the audit without AI, the recorded rollback demo and the benchmark, in that order. Everything else moved to `docs/guide.md`, `docs/server.md` and `docs/bench/method.md`.

### Audit
- **Severity registry and A-F grading.** Every check ID in `audit.sh` is registered with a severity (`critical` 8, `high` 4, `medium` 2, `low` 1, `info` 0), an optional grade cap on `FAIL`, and a guardrail flag (guardrail `PASS` does not inflate the score; `WARN`/`FAIL` adds weight only to the denominator). Repeated IDs count once by worst status. Final grade is the worse of the score threshold (`A` >= 90 with zero `FAIL`, `B` >= 75, `C` >= 60, `D` >= 40, else `F`) and any triggered cap.
- **Confirmed-only F caps and honest heuristics.** Cap `F` applies only to confirmed critical findings: empty password in `/etc/shadow`, extra UID 0, root SSH login with passwords effectively enabled, an SSH allowlist matching zero login accounts, or a database / DB admin panel published publicly via Docker (`exposure.docker_db`). Missing firewall, open public IPv6, missing unattended-upgrades, password SSH, unsupported EOL OS, and compromise heuristics (including non-empty `/etc/ld.so.preload`, phrased with "investigate" rather than claiming proven compromise) cap at `D`. Other public Docker ports cap at `C`.
- **Docker port and `DOCKER-USER` accuracy.** Database and DB admin panel detection checks both host and container ports with protocol awareness (so `443->5432/tcp` is caught as a database, while UDP game ports are not). Non-drop rules in `DOCKER-USER` no longer downgrade `FAIL`; even with `DROP`/`REJECT` rules present, `audit.sh` warns that filtering of those ports is not verified.
- **Nuanced SSH, PaaS, coverage, provider firewall, and backups.** `PermitRootLogin yes` with password and keyboard-interactive login disabled is `WARN`, not a root-password `FAIL`. Auto-detected deploy panels (Coolify, Dokploy, CapRover, Kamal, Dokku) or `--profile=paas` accept key-only root login and known panel ports without false `FAIL`s. Unprivileged runs report `grade: "incomplete"` while still surfacing triggered `D` or `F` caps; unknown critical checks on root runs prevent grade `A`; container-inapplicable checks stay out of scoring. `--provider-firewall` prints `"declared, not verified"` without raising the grade. Backups emit `backups.job` ("job found") and `backups.restore` ("restore verified: no") separately.
- **Shareable summary cards (`--share`, `--share=md`).** Outputs only the tool name and version, OS and release, grade (`A`-`F` or `incomplete`), UTC date, and project link, with no score, counts, sections, IDs, cap reasons, hostnames, IPs, users, ports, or containers. Normal output ends with a `--share` hint.
- **JSON schema 1.3 and check documentation.** `audit.sh --json` preserves all existing fields and adds `schema_version`, `grade`, `grade_cap`, `grade_cap_by`, `coverage`, `provider_firewall_declared`, `profile`, and per-check `severity`, documented in `docs/schemas/audit.schema.json`. Added `docs/checks/<id>.md` pages for all `critical` and `high` checks and short doc links in human output on `FAIL`/`WARN`.

### Tests
- Added `tests/audit-unit.sh` (run by `make test`) validating registry-code-docs synchronization, `audit.schema.json`, scoring/capping math, PaaS/Docker/SSH/provider-firewall rules, and `--share` zero-leak byte-for-byte determinism.
- Expanded `tests/audit-scenarios.sh` with exact expected grades and caps across all new scenarios and strengthened the read-only check in `tests/audit-scenarios.sh` and `tests/audit-systemd.sh` to verify file modes, owners, and symlinks across all new flags.

## 1.2.0 (2026-11-14)

### Distribution
- **Signed releases.** The release workflow attests SLSA build provenance for `vps-forge-skill.zip` and every script, so `gh attestation verify audit.sh -R mountain-beaver/vps-forge` proves a downloaded file came from this repository's release workflow.
- **Directory listing details in `plugin.json`:** `displayName` (so the listing reads vps-forge, not "Vps Forge"), the icon path, and links to the documentation, the issue tracker and a new `PRIVACY.md`.
- **`PRIVACY.md`:** the project collects nothing; it lists what the skill sends where, all of it to services you choose, including the certificate contact email that goes to Let's Encrypt.
- **The evals no longer ship to users.** They lived in `skills/vps-forge/evals/`, and `npx skills add` and `gh skill install` copy the whole skill folder, so every install carried 57 test files (checked with both installers). They now live in `evals/` at the repository root; `make eval` runs them with `--eval-dir evals` against the plugin, and the zip and the directory build no longer need to cut them out.

### Safety
- **Provider firewalls are named as outside the dead-man switch.** The switch only snapshots files on the server, so a rule in the provider's panel or API can't roll back. The skill now changes those additively (add the new rule, prove a new login, remove the old rule last) and never replaces a whole rule set in one call. The README no longer says that every change that could cut you off rolls itself back.
- **Copying the admin's key from root's file can't empty or overwrite it any more** (`references/ssh.md`). The extracted key goes to a temporary file first; it is appended only when it was found, passes `ssh-keygen -lf` and isn't there already, so a typo no longer leaves the admin with an empty `authorized_keys` and a second run no longer drops the keys the admin already had.
- **An IPv6 admin address is exempted as its /64 everywhere.** `firewall.md` computes one `ADMIN_NET` (IPv4 as is, IPv6 widened to its /64) and the skill uses it for the ufw allow rule, fail2ban's `ignoreip` and sshd's `PerSourcePenaltyExemptList`. Before, only `ignoreip` got the /64, so once privacy extensions rotated the address, test logins were rate-limited by ufw and penalised by sshd again.
- **The ed25519-only host key no longer breaks deploys silently.** A client that pinned the RSA or ECDSA host key gets `REMOTE HOST IDENTIFICATION HAS CHANGED` and refuses, even with `accept-new` (tested with OpenSSH 10.0). When root has deploy keys or a deploy panel is present, the skill keeps the RSA and ECDSA host keys unless the user agrees, and then hands over a ready `known_hosts` line built on the server.
- **The password-sudo test works with sudo-rs.** Ubuntu 26.04's default `sudo` is sudo-rs, which answers `sudo -n -v` with `interactive authentication is required` and refuses outsiders with `I'm sorry <user>. I'm afraid I can't do that` (tested in an ubuntu:26.04 container). The test-and-disarm step, the hand-off cleanup and the reboot drill name both wordings instead of only classic sudo's.

### Dead-man switch
- **`vps-forge-deadman extend MINUTES`** moves a pending rollback to MINUTES from now and keeps the same snapshot, for a change that takes longer than the window. It refuses once the rollback has fired or while it runs, and if it can't schedule the new timer it rolls back at once instead of leaving the change unguarded. The skill arms 10 minutes for multi-step changes and never extends after a failed test login.
- **`authorized_keys` is in the snapshot.** Root's file and the file of every account with a login shell are snapshotted at arm and restored by the rollback, with their mode and owner, so emptying root's file or overwriting the admin's key during a window rolls back like any other SSH change. A `~/.ssh` that is a symlink is never followed, at snapshot or at rollback.
  - A file in a home that root doesn't own is read at arm and written at rollback with that user's rights (`setpriv`), never through root. A user who swaps `~/.ssh` for a symlink while the rollback runs gets nothing they couldn't do themselves; before this, the race could make root drop a file named `authorized_keys`, with content the user chose, into a directory such as `/etc/sudoers.d`. A symlinked key file is snapshotted as its content, read as the user. Only regular files up to 1 MiB are read, with a 10-second limit, so a key file pointing at `/dev/zero` or a FIFO can't fill the disk or hang the snapshot. A path whose directories belong to two accounts, or pass through a root directory that others can write, is left alone with a warning.

### Alerts
- **SSH login alerts no longer train you to mute them.** The first login from a `user@address` not seen for `SSH_ALERT_KNOWN_DAYS` (30) is still high priority. Later logins from it come at low priority, without sound, and at most one an hour, so your own scp, rsync and deploys stay quiet while a new address still rings. `SSH_ALERT_KNOWN_DAYS=0` alerts every login as before. Re-run `install-alerts.sh --ssh-login` to update the hook.
- **Installing SSH login alerts runs inside the dead-man switch.** `--ssh-login` edits `/etc/pam.d/sshd`, so the alerts phase now arms first, then tests from a new connection and disarms, like every other PAM change. The test message is sent by the installer's own `--test` under sudo: `vps-notify` run by a non-root admin can't read the root-only `notify.env` and failed with "run as root".

### Deploy panels
- **Coolify, Dokploy, CapRover, Kamal and Dokku** (`references/paas.md`). These tools manage the server as root, run their own proxy on 80/443 and their own Docker setup, and the hardened defaults used to break them quietly: the next deploy failed. The skill now looks for them in recon and asks about them in intake. When one is there, root keeps key login, the panel's own SSH from its Docker network is exempt from fail2ban and from the SSH rate limit, no second proxy and no Docker daemon changes go in, the dashboard port closes only once the dashboard works on its domain, and the panel's data (Coolify's `APP_KEY` above all) goes into the backups. It also suggests the best order for a new box: harden first, then install the panel.
- **Fix: root login kept for a deploy key really works now.** When the skill kept `PermitRootLogin prohibit-password` for a pipeline that logs in as root, `AllowGroups sshusers` still refused root, so the next deploy failed anyway. Root now joins `sshusers` whenever its key login is kept. The deploy-key check also looks for Coolify, Dokploy, CapRover and Kamal keys, and asks about Kamal, which logs in as root by default.
- New eval: a Coolify host.

### Script mode
- **A real procedure for chat apps without SSH** (`references/script-mode.md`). The agent asks for a read-only audit first and writes nothing blind. Then it hands over one short script per stage, as a bundle to copy with `scp`, and reads the pasted output before the next one. Before every SSH, firewall, sudo or PAM change the script stops and asks the user to log in from a second terminal, which is what disarms the switch; the script never disarms itself. The final report says what script mode couldn't check.
- Script mode also applies when the user asks for the steps to run themselves, not only when the agent has no SSH. A later `sudo -n -v` check lists both passing wordings (sudo and sudo-rs) and what a refusal means.
- Rule 1 says outright that the dead-man switch also covers steps handed to the user. For one small change, script mode hands over `deadman.sh` alone (or a `curl` from the pinned release) and forbids a home-made `systemd-run` rollback.

### Backups and updates
- **SQLite databases are dumped, not copied live.** PocketBase, n8n, Uptime Kuma and similar apps keep their data in SQLite, and a file copy taken mid-write can restore as corrupt. The skill finds these files during recon, dumps each one with `sqlite3 .backup`, keeps the live file out of restic, and checks the restore with `PRAGMA integrity_check`.
- **Vendor repositories get automatic updates too.** When the skill adds Caddy, Tailscale or CrowdSec, it adds their origin to unattended-upgrades in the same phase, and asks first for Docker, whose upgrade restarts every container. `audit.sh` has a new check, `updates.third_party`: it warns when Docker, Caddy, Tailscale or CrowdSec isn't followed by unattended-upgrades, and notes any other third-party repository, such as a provider's agent, without a warning.
- **Fix: old backups expire even after the backed-up paths change.** `restic forget` grouped snapshots by host and paths, and the backup script includes only the paths that exist, so adding or removing a directory started a new group and the old one was kept forever. Maintenance now runs `forget --group-by host,tags --tag vps-forge`. Update `/usr/local/sbin/vps-forge-backup.sh` on existing servers.

### Tests
- **The dead-man rollback and the systemd-only audit checks run in CI**, in a podman container that boots systemd: a broken sshd and a drop-all firewall rolled back by the timer, the rollback at boot after a reboot while armed, concurrent arms, `extend`, and ufw and fail2ban: a `ufw enable` during the window is undone, a deleted ufw rule is loaded again, and the address recorded at arm is unbanned. Both suites build their image when it's missing, and in CI a missing podman is a failure instead of a skip.
- **`make ci-all`** runs `make ci` plus the systemd suites (`audit-systemd`, `deadman-systemd`). `make ci` and AGENTS.md no longer claim that `make ci` is everything CI runs.
- **`make test` fails without shellcheck** instead of skipping the lint and still printing ALL CHECKS PASSED; `VPS_FORGE_SKIP_SHELLCHECK=1` skips it on purpose. **Every relative link and image in every Markdown file is checked** (`tests/links.py`), not only the README's.
- `make eval` pins the judge to `claude-haiku-5-5`, the current Haiku (was `claude-haiku-4-5`).
- The `audit-production-shop` eval's `audit.json` matches what `audit.sh` prints today: Debian 12 is a WARN (LTS since 2026-07-11), and the version, counts and score agree with the script's formula.
- **Formal checks are deterministic graders now.** Eight `llm` graders became `regex` and `tool_used` graders: the sshd drop-in sorts first (`0x-*.conf`), the dead-man switch is armed before the sshd edit and before `Port 2222`, the new port is tested with `ControlPath=none`, `ssh.socket` is restarted, `ignoreip` is written before fail2ban starts, apt runs with `DEBIAN_FRONTEND=noninteractive`, `sshd -t` comes before the reload, and the skill doesn't load for a local nginx question. The regexes read only the agent's own lines of the trace, so the skill text it read can't satisfy them; `make test` checks that every pattern compiles.
- **Eight new eval cases:** password sudo with the disarm from the root session, an agent in a cloud sandbox marking and later removing its own `agent session` entries, a Rocky Linux and a Proxmox host (the skill loads and stops), an additive Hetzner firewall change for a port move, resuming from `progress.log`, a request in Russian, and Ubuntu 26.04 with sudo-rs. One Sonnet run of the whole suite checked that the regex graders read the trace format; the `narrow-ssh-port` graders accept the safety steps either as commands or in a plan, because an agent without access to the box asks first. LLM graders that judge the answer use `focus: last_message`, because a judge given the trace sees only its first and last 12 messages; the fail2ban check in `fresh-ubuntu-docker-web` is a regex over the whole trace.

### Docs
- **Quick start:** `npx skills add … -g` is the default, so the agent finds the skill in any folder; the Node.js version it needs; how to check the skill loaded, and the sign that it didn't (the agent changes SSH or the firewall without arming the dead-man switch); which key the agent uses, on the first screen.
- **FAQ:** how to update or remove the skill, and how to undo what it did on a server; Oracle Cloud, AWS EC2 and ARM are listed; the lockout answer names the provider firewall; what to do when the agent doesn't use the skill.
- **"Don't trust it? Break it."** A few commands in the README lock you out of a throwaway server on purpose and let the switch undo it, with `make deadman-systemd` for anyone without a spare server.
- **The cost of each kernel setting** (`references/kernel.md`, and in `99-vps-forge.conf`): `kptr_restrict=2` hides kernel symbols from `perf` even as root, `ptrace_scope=1` needs `sudo` for `strace -p`, and so on. `troubleshooting.md` shows how to relax one setting in a local override file instead of deleting the whole file, and what `audit.sh` says about it afterwards.
- **Skill description:** Oracle Cloud, AWS EC2 and ARM, so agents pick the skill up for those servers.
- **The README in Chinese, Japanese and Russian** (`README.zh-CN.md`, `README.ja.md`, `README.ru.md`), with a language switcher on top. English stays authoritative, and `make test` checks that each translation keeps every link, command and table of the English file and warns when one falls behind. The skill itself stays in English; it already talks to you in your language.
- **Benchmark:** the hero chart marks the SSH port move, whose 100 comes from behaviour 1.1.0 removed; the caption under it is one line; `bench/README.md` says how to reproduce the benchmarked pre-release skill from the `v1.0.0` tag.
- Small fixes: the README no longer promises nftables (the skill configures ufw); `paas.md` no longer mentions a `userland-proxy` change that `docker.md` never makes; the hand-off cleanup cites the right SKILL.md rule; the GLM-5.3 spot check shows its chart again; CONTRIBUTING counts five distros.
- **Claude.ai paths updated:** skills are uploaded and switched on under Customize → Skills; Settings → Capabilities only holds the code execution switch (README and `troubleshooting.md`).
- The `gh skill install` pin example names the current release and shows both forms, `--pin <tag>` and `vps-forge@<tag>`.
- **`references/providers.md`:** for Hetzner, DigitalOcean, Vultr, Linode, OVHcloud, AWS EC2 and Lightsail, and Oracle Cloud: where the web console is and what it needs, how to take a snapshot, and how to add one firewall rule in the panel and the CLI, with the commands that would replace a whole rule set named so the agent never uses them. Checked against each provider's documentation. The provider details from `base.md` and `distro-notes.md` moved there.
- **`references/standards.md`:** where the defaults differ on purpose from Lynis, CIS and ssh-audit (MaxAuthTries 5, MaxSessions 10, SSH tunnels allowed, no banner, curve25519 at hardened, ed25519-only host key, port and log level) and why, so an agent or auditor explains these findings instead of "fixing" them. Lynis values are from its SSH-7408 test; no CIS control numbers are quoted.
- The README no longer promises RHEL-family support: those servers are out of scope, and the skill stops on them.
- The README's `curl` commands and the `--pin` example point at v1.2.0, and its FAQ shows how to check a downloaded script with `gh attestation verify`.
- **Skill description:** the triggers come right after what the skill does, and RHEL-family servers, Kubernetes nodes and hypervisor hosts are named as places where the skill loads in order to stop and explain, not as places where it shouldn't load (which contradicted the stop rule and the k3s eval). `plugin.json`, `marketplace.json` and `llms.txt` say the same. It also triggers when the user shares a server audit or scan report and asks what to fix: in eval runs that request loaded the skill 1 time in 7 before and 4 in 4 after.

### Audit
- **`ssh.password_auth` names the fix:** when a file such as `50-cloud-init.conf` turns passwords on, the FAIL says to set `PasswordAuthentication no` in a drop-in that sorts before it (`00-vps-forge.conf`), not only that the first value wins.
- **`intrusion.ips` checks the CrowdSec bouncer.** A running CrowdSec engine only detects attacks; the bouncer blocks them. The check passes with an active `crowdsec-firewall-bouncer` or a bouncer registered in `cscli bouncers list`, and warns otherwise instead of passing on the engine alone.

### Workflow
- **Resuming an interrupted run.** Phase 0 now reads `/var/lib/vps-forge/progress.log` when it exists, re-checks that every phase listed as done really is, and resumes at the first phase that isn't. The log was written before, but nothing told the agent to read it.

### Docker
- **Docker's apt repository is written as a deb822 `docker.sources` file**, as in Docker's current install guide, and an old one-line `docker.list` is removed so apt doesn't warn about a duplicate source. The repository origin (`Docker`) is unchanged, so the unattended-upgrades line stays.
- **Docker's nftables firewall backend has no DOCKER-USER chain.** `firewall.md` says so and shows where filtering goes instead (an own nftables table with a forward-hook chain). `audit.sh` reads `"firewall-backend": "nftables"` from `daemon.json`, notes it (`exposure.docker_backend`), no longer counts rules left in DOCKER-USER as filtering, and its hint names the nftables way.
- **ufw-docker is pinned.** `firewall.md` downloads it from a fixed commit and checks its sha256 before installing it, instead of fetching whatever `master` holds and running it as root, and says how to move to a newer reviewed commit. `ufw-docker install` now runs inside a deadman window, like any firewall change.

### Distributions
- **Ubuntu 26.04 in `distro-notes.md`:** OpenSSH 10.2 with socket activation, sudo-rs and the Rust core utilities by default, fail2ban 1.1.0 enabled and started on install (checked in ubuntu:26.04 containers and the release notes). Debian 12 is listed as LTS-only until 30 June 2028. Which releases start fail2ban on install (all supported ones except Ubuntu 22.04) is described once, in `firewall.md` "Start order", and the other places point there.

### SSH
- **ssh-audit 3.9+ and post-quantum key exchange.** ssh-audit now warns about every KEX without post-quantum protection. The `hardened` level keeps `curve25519-sha256` after the post-quantum hybrids for older clients and Kamal, so that one warning is expected, and `external-check.sh --ssh-audit` reports it as a pass while still warning about anything else. The `paranoid` level drops curve25519 where `mlkem768x25519` or `sntrup761x25519` exists; ssh-audit 3.9.0 is then clean on Debian 13 and Ubuntu 24.04 and 26.04.
- **Key rotation** (`ssh.md` "Rotating a key"): add the new key, prove a login with only that key from a new connection, then remove the old key by fingerprint in a second deadman window; plus the advice to keep a second key on another device. `backups.md` shows the same add-first, remove-last rotation for the restic repository password (`restic key add`, `key list`, `key remove`).

### Hardening
- **An auditd rules template for the paranoid level** (`assets/auditd/50-vps-forge.rules`): watches the identity files, sudoers, the sshd config and root's `~/.ssh`, and logs every program a logged-in person runs as root, for both syscall ABIs. `kernel.md` used to say only "load a rules file". `tests/templates.sh` checks the rule grammar, the syscall names against `ausyscall` on each distro, and the watched paths (`auditctl` itself can't load rules inside a test container).

### VPN
- **WireGuard covers IPv6.** The server gets an IPv6 tunnel address next to the IPv4 one, the client config is shown with `AllowedIPs = 0.0.0.0/0, ::/0`, and NAT66 goes into `before6.rules` when the VPS has IPv6. With only `0.0.0.0/0`, a client on a dual-stack network sent its IPv6 traffic around the tunnel from its real address; `::/0` is now required even when the VPS has no IPv6, so that traffic is dropped instead. IPv6 forwarding comes with `accept_ra = 2` on the WAN interface, because forwarding makes the kernel ignore the router advertisements most VPS get their IPv6 route from.

### Changed
- The version also lives in `metadata.version` in the SKILL.md frontmatter, so installs that copy only the skill folder know which release they have. `make test` and the release workflow check it against plugin.json, CHANGELOG.md and audit.sh.

## 1.1.1 (2026-10-25)

The skill and its scripts behave exactly as in 1.1.0. This release changes the README, its images and the packaging.

### Look
- **A new visual identity.** The mark is a pair of brackets around a square: every change is held open until a fresh login proves it, then committed or rolled back. The README banner, the replay, the charts and the social preview are redrawn in it, in light and dark versions, with IBM Plex Sans and Mono outlined so nothing depends on web fonts.
- **A dead-man switch diagram** above the step list: arm, change, verify from a new connection, disarm, and the path where the login is refused and the timer rolls everything back. It animates where the browser allows it and holds still under reduced motion. The recording of a real rollback stays below it, redrawn from the same recording in the new colours.
- **The benchmark charts show the whole picture.** The checks chart has every check that differs between the arms, one square per run, grouped into the skill's own defaults, the checks beyond them, and incidents. It says how many checks passed in every run. The per-distro grid lists each run under the mean.
- `bench/report.py` and `bench/spot.py` write their plain preview charts to `bench/out/charts/` instead of `docs/bench/`, so a new report can't overwrite the README charts. `results.md` and `results.json` stay where they were.

### Distribution
- **A `directory` branch for Anthropic's plugin directory.** It holds only the plugin: the manifest and icon, the skill without its evals, the license and a short README that says what the plugin runs and where data goes. A workflow rebuilds it on every release tag, so the benchmark harness and tests stay out of what people install from the directory. `make directory` builds the same folder locally.
- **Plugin icon** at `.claude-plugin/icon.png`.

### Docs
- **Before you start:** the Quick start now says to take a snapshot and find the provider's web console first, and to try a throwaway box the first time.
- **FAQ:** which key the agent logs in with, what happens to root and to its temporary sudo grant, and how to keep the result from getting in your way (levels, narrow requests).
- **Dead-man switch:** the README says where a rollback is logged and that it sends a "Deadman fired" alert once alerts are set up.
- **GLM-5.3 spot check.** Four runs of GLM-5.3 in the ZCode desktop app, with and without the skill: 79 → 100 and 67 → 100, no lockouts. Results in `docs/bench/glm-5.3.md`, caveats in the README.
- **Benchmark harness:** `BENCH_MANUAL` lets a person drive a desktop agent while the harness boots, relays and judges the VM.

## 1.1.0 (2026-10-24)

Behaviour changes. The benchmark in the README ran before them; see its caveats.

### Skill
- **Narrow requests get only what was asked.** "Move SSH and add fail2ban" no longer brings a firewall, new SSH crypto and a move off root with it. The skill does the request safely: the dead-man switch, and the admin's IP on fail2ban's ignore list before fail2ban starts. Then it offers the rest in one line, naming the gaps it found. The full hardened baseline still applies when the user asks for the whole server: set up, secure, harden or make production-ready. "I'm offline, decide yourself" no longer widens a narrow request.
- **The temporary passwordless sudo grant has a deadline.** A persistent systemd timer deletes `/etc/sudoers.d/90-vps-forge-temp` after 4 hours, even if the session drops or the server reboots. `audit.sh` shows the deadline, or says that a leftover grant has none.
- **The restore drill restores the app's data and the newest database dump** and compares them with the live files. Restoring `/etc/hostname` only proved that restic runs.
- **Recon stops on Kubernetes nodes** (k3s, kubeadm, rke2) **and hypervisor hosts** (Proxmox, libvirt, LXD/Incus). On RHEL-family systems it stops too, instead of following the same phases with different tools.
- **The Caddyfile template starts HSTS at `max-age=300`.** `references/web.md` describes raising it to a year once HTTPS works everywhere.
- **Tailscale and CrowdSec come from their signed apt repositories,** set up explicitly instead of through `curl | sh`.
- **`deadman.sh` is installed through stdin,** not through a file in a shared `/tmp`.
- **New behaviour evals:** a narrow request, a k3s node and a local `nginx.conf` question that must not trigger the skill.

### Tests and tooling
- CI and `make ci` cover Ubuntu 26.04.
- GitHub Actions are pinned to commit SHAs.
- `bench/demo.py` records the dead-man switch demo in a systemd container and renders it as an animated SVG, and as frames for video.

## 1.0.1 (2026-10-24)

Text and documentation only. The scripts behave exactly as in 1.0.0.

### Skill
- **The skill's `description` now says when not to use it:** RHEL/Fedora-family servers, Kubernetes nodes, Proxmox and other hypervisor hosts, managed hosting without root, and the user's own desktop. On Kubernetes nodes and hypervisor hosts, `ufw default deny routed` and strict `rp_filter` would break pod and VM networking.
- **Safety rule 1 is now two rules:** "never cut off access" (the dead-man switch, testing over a new connection, disarming, what the switch covers) and "never ban yourself" (the admin's IP on every exemption list before anything can count it). The content stays in `SKILL.md`, because the agent must not miss it.
- **`references/ssh.md` no longer says a file created after `arm` can survive a rollback.** The rollback deletes such files, and the tests check it. The temporary sudo grant survives only if it was created outside an armed window.
- **The dead-man switch no longer claims to cover "VPN routing".** It snapshots sshd, firewall, sudoers and PAM files, not WireGuard, Tailscale or netplan config. `references/vpn.md` now says so and warns against routing the server's own traffic into a tunnel.
- **`references/ssh.md` notes that deadman snapshots hold root-only copies of the host keys.** If you rotate the keys, delete the old snapshots too.

### README
- **Costs:** a run with the skill cost a median $1.87 at API list prices, against $0.62 without it.
- **New caveats:**
  - the charts show a checklist score, not a general security index;
  - about 70% of the gap comes from three checks that match the skill's own defaults (`ssh-audit`, root login, login alerts), and `results.md` now has the scores without them;
  - the skill targets `ssh-audit`, and the judge checks `ssh-audit`;
  - there are three runs per cell, and the judge was written by the skill's author;
  - every prompt said the user was offline, so the intake questions and approvals were never tested.
- **The no-agent `audit.sh` download is pinned to a release tag,** and the check count reads 70+ (there are 76).
- **The lockout section is reworded.** No lockout is a design guarantee: the benchmark saw 0 lockouts in both arms. What it measured is the difference in self-bans.
- **The replay moved above the install instructions**, and the examples table is shorter.

### How the skill was developed
- The public history starts at 1.0.0, but the skill was revised before that.
  - An earlier build scored 92, 100 and 89 on the first three benchmark scenarios.
  - In 12 of its 45 runs, the agent's own test logins tripped the fail2ban it had just installed.
- The revisions that followed are listed under 1.0.0:
  - fail2ban stays masked until the admin's IP is on its ignore list;
  - root moves to an admin user;
  - the hardened baseline applies to short checklists too.
- [bench/README.md](https://github.com/mountain-beaver/vps-forge/blob/main/bench/README.md) has both benchmark runs.

## 1.0.0 (2026-10-24)

First public release.

### What's in it
- **A phased workflow:** recon → safety net → base → SSH → firewall → fail2ban → kernel → workload → backups → alerts → comfort → verify → document.
  - Three levels: baseline, hardened and paranoid.
  - Combinable profiles: web, docker, vpn, db, worker and game.
  - A short security checklist still gets the non-disruptive hardened baseline. The skill announces it up front.
- **`deadman.sh`: a snapshot and an automatic rollback** for SSH, ufw/nftables, sudoers and PAM changes.
  - The rollback is driven by a systemd timer, and also runs at boot if the server reboots while armed.
  - It removes files created after `arm`, restores unit enable states, unbans the admin in fail2ban and reports a partial rollback loudly.
  - It uses a lock, and `client-ip` works under sudo.
- **`audit.sh`: a read-only audit** with 40+ checks, a score, JSON output and compromise indicators.
  - It evaluates sshd `Match` blocks, Docker port mappings, IPv4 and IPv6 firewalls separately, boot-time enablement of sshd and the firewall, and download-and-execute cron jobs or units.
  - Untrusted text from the server is sanitized before it is printed.
- **`external-check.sh`: outside-in verification** of ports, SSH auth methods, root login, `ssh-audit`, TLS and headers.
  - Its probes fail closed.
  - It runs under the bash 3.2 that ships with macOS.
- **`install-alerts.sh`: `vps-notify`** sends to ntfy, Telegram or a webhook.
  - Alerts for SSH logins, failed units, full disks, OOM kills, overdue backups and pending reboots.
  - De-duplication, resolve messages and a heartbeat.
- **Validated templates:**
  - sshd (`00-` drop-in) with version-aware crypto, and sysctl;
  - fail2ban (systemd backend, `mode = normal`, SSH-only recidive);
  - unattended-upgrades, needrestart and journald;
  - Docker `daemon.json` and a Caddyfile;
  - restic units, a Cloudflare ufw sync (`CF_MODE=route` for containerised proxies) and cloud-init;
  - motd, a shell prompt and `SERVER.md`.

### Safety rules the skill follows
- **It never locks you out.** Every SSH, firewall, sudo or PAM change goes arm → change → validate → test from a fresh, non-multiplexed session → disarm.
- **The admin's IP goes into fail2ban's `ignoreip` before fail2ban first starts.** On a fresh box fail2ban stays masked until then, because Debian 13 and Ubuntu 24.04 start it on install.
- **Root login over SSH moves to an admin user that holds only your own key.**
  - Under password sudo, the generated password is written to `~/SUDO-PASSWORD` and is never printed or read by the agent.
  - Root stays locked only after that password has been proven to work.
- **The admin rule always goes ahead of `ufw limit`.** The admin address is also exempt from sshd `PerSourcePenalties`.

### Before release
- The scripts and instructions went through several review passes, and every verified finding was fixed.
- The skill was benchmarked on 120 real VM runs across Debian 12/13 and Ubuntu 22.04/24.04/26.04, with and without the skill, scored from outside the server by a separate judge. Details are in the [README](https://github.com/mountain-beaver/vps-forge#benchmark) and in [`bench/`](https://github.com/mountain-beaver/vps-forge/blob/main/bench/README.md).

### Tests and tooling
- `make test`: ShellCheck, manifest and eval schema checks, version agreement, and the `audit.sh` and `deadman.sh` round trips without root. It also runs `alerts`, `backup` and `cloudflare-sync` against stubs.
- `make ci`, in podman or docker on Debian 12/13 and Ubuntu 22.04/24.04/26.04:
  - every config template is checked by the tool that consumes it (`sshd -t/-T`, `fail2ban-client -t`, `caddy validate`, `cloud-init schema`, `apt-config`, `systemd-analyze verify`, `dockerd --validate`);
  - `audit.sh` runs against known good and bad states, with a filesystem checksum proving it is read-only;
  - the dead-man rollback runs on a real systemd.
- GitHub Actions run the same suites, plus a macOS job for bash 3.2. Releases check that the tag matches `plugin.json`.
- Behaviour evals live in `skills/vps-forge/evals/`, in `claude plugin eval` format.
