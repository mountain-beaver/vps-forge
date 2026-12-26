# vps-forge guide

## Quick start

**1. Install the skill** for whichever agent you use. One command covers most of them:

```bash
npx skills add mountain-beaver/vps-forge -g
```

It asks which agents to install for. `-g` installs it for your user, so the agent finds it in any folder; leave it out to install into the current project only. The command comes from the open [`skills`](https://github.com/vercel-labs/skills) installer and needs Node.js 22.20 or later; no Node? Use the GitHub CLI or the zip below. To check it worked, ask your agent "which skills do you have?" and look for `vps-forge`. Then watch for one sign while it works: the agent runs `vps-forge-deadman arm` before every SSH or firewall change. If it changes either without arming first, stop it, because the skill isn't loaded ([FAQ](#faq)).

**2. Talk to your agent about your server.** You don't need special words:

> I just bought a VPS at 203.0.113.10, I log in as root. Make it a proper production server for my Docker app on app.example.com, with backups and alerts to my phone.

The agent picks up the skill, asks up to four short questions, shows a plan and works through it phase by phase. It logs in with your own SSH key and gets none of its own, creates an admin user that holds only that key, and turns root login off only after the new login works.

> [!IMPORTANT]
> **Before you point it at a server you care about:** take a provider snapshot, and find your provider's web console (VNC or serial). The agent checks that you know where the console is before its first risky step. If a change cuts off SSH, the [dead-man switch](#every-risky-change-has-an-automatic-undo) rolls it back on a timer (5 minutes by default, 10 for longer changes), and the console covers everything else. First time? Try it on a throwaway box.

<details>
<summary><b>Claude Code</b>: install as a plugin</summary>

```bash
claude plugin marketplace add mountain-beaver/vps-forge
claude plugin install vps-forge@vps-forge
```

Inside a session you can do the same with `/plugin marketplace add mountain-beaver/vps-forge`, then pick it in `/plugin`. To update later, run `claude plugin update vps-forge@vps-forge`.
</details>

<details>
<summary><b>Codex, Cursor, GitHub Copilot, Gemini CLI, Antigravity, OpenCode, Windsurf, Cline, Amp, Roo</b>: one agent at a time</summary>

Pass the agent to the installer, and `-g` for a user-wide install:

```bash
npx skills add mountain-beaver/vps-forge -g -a codex
```

| Agent | `-a` value |
|---|---|
| Codex | `codex` |
| Cursor | `cursor` |
| GitHub Copilot | `github-copilot` |
| Gemini CLI | `gemini-cli` |
| Antigravity | `antigravity` |
| OpenCode | `opencode` |
| Windsurf | `windsurf` |
| Cline | `cline` |
| Amp | `amp` |
| Roo Code | `roo` |

The full list of about 80 agents is in the installer's [agent table](https://github.com/vercel-labs/skills/blob/main/docs/agents.md).
</details>

<details>
<summary><b>GitHub CLI</b>: <code>gh skill install</code></summary>

```bash
gh skill install mountain-beaver/vps-forge vps-forge --agent cursor --scope user
```

`--agent` takes names such as `claude-code`, `codex`, `cursor`, `github-copilot`, `gemini-cli` and `opencode`; `gh skill install --help` lists them all. Pin a release with `--pin v1.3.0`, or name it with the skill: `vps-forge@v1.3.0`.
</details>

<details>
<summary><b>Claude.ai and Claude Desktop</b>: upload a zip</summary>

Download `vps-forge-skill.zip` from the [latest release](https://github.com/mountain-beaver/vps-forge/releases/latest) and upload it under Customize → Skills: "+", then "Create skill" → "Upload a skill". Code execution has to be on (Settings → Capabilities).

A chat app can't SSH into your server, so there the skill works in **script mode**. It first gives you a read-only audit to run and paste back, then one short script per stage. Before every SSH or firewall change, the script stops and asks you to log in from a second terminal; if that login fails, the server undoes the step by itself. You run everything yourself, so the agent only knows what you paste back, and the outside-in check needs a Mac, Linux or WSL terminal.
</details>

<details>
<summary><b>Any other agent</b>: copy the folder</summary>

```bash
git clone https://github.com/mountain-beaver/vps-forge
mkdir -p ~/.agents/skills && cp -r vps-forge/skills/vps-forge ~/.agents/skills/   # or your agent's skills folder
```

If your agent doesn't support skills at all, tell it to read `skills/vps-forge/SKILL.md` and follow it. The skill is plain Markdown and bash.
</details>

## What you say, what you get

| You say | The agent does |
|---|---|
| "Put my Docker app on this new VPS, with HTTPS." | Admin user with your key, root and passwords off, firewall with 22/80/443 only, Caddy with TLS, tested backups, alerts. |
| "Audit my server. Change nothing." | A read-only report ranked by severity, and a plan. |
| "Move SSH to 2222 and add fail2ban. Nothing else." | Exactly that, done safely, and a one-line offer of the rest. |
| "Send alerts to my phone." | ntfy, Telegram or webhook alerts for logins, failures, full disks and backups. |
| "SSH only through Tailscale." | Public SSH closes only after a VPN login works. |
| "Is my server hacked?" | A compromise check. If it finds signs, it stops and guides a rebuild. |
| "Get this VPS ready for Coolify." | The same hardening, but root keeps key login for the panel, its proxy owns 80/443, and its dashboard port closes once your domain works. Also for Dokploy, CapRover, Kamal and Dokku. |

## See it work

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/replay-dark.svg">
    <img alt="Replay of a real benchmark run on a fresh Debian 13 VPS. The user asks for a production server for a Docker app with daily backups and phone alerts, and says they are offline. The agent's own progress messages follow: recon with a baseline audit of 78 out of 100, safety net, SSH hardening tested from a new connection, firewall, fail2ban, a Docker port check, a backup with a verified restore, phone alerts, and a final audit of 100 out of 100." src="assets/replay-light.svg" width="880">
  </picture>
</p>

## Every risky change has an automatic undo

One wrong `sshd` or firewall change can make a server unreachable. So every SSH, firewall, sudo or PAM change runs inside a **dead-man switch**:

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/deadman-diagram-dark.svg">
    <img alt="Diagram of the dead-man switch. Arm: snapshot the configs and start a 5-minute timer. Change: edit sshd, the firewall, sudo or PAM. Verify: log in again over a brand-new connection. Disarm: the login works, the timer is off and the change is kept. If the login is refused, nobody can disarm, and at 5:00 every change is rolled back from the snapshot, also after a reboot." src="assets/deadman-diagram-light.svg" width="880">
  </picture>
</p>

1. `deadman.sh arm` snapshots the SSH, firewall, sudo and PAM config and the `authorized_keys` files, and starts a 5-minute systemd timer.
2. The agent makes the change and validates it (`sshd -t`, `visudo -c`, `nft -c`).
3. It logs in again over a **new** connection that can't reuse the old one.
4. Only if that login works does it disarm the timer.

If the new login fails, nothing else happens: the timer restores the snapshot, unbans you in fail2ban and puts the services back as they were. It does the same at boot if the server restarts while the switch is armed.

It can't undo what lives outside the server: a firewall in your provider's panel (Hetzner, DigitalOcean, AWS security groups) or a network change at the provider. For those the agent adds the new rule first, proves a new login works, and only then removes the old one, so a mistake leaves an extra rule open rather than you locked out. Every rollback is logged to the journal as `vps-forge-deadman`, and once phone alerts are set up, it also sends a high-priority "Deadman fired" push.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/deadman-dark.svg">
    <img alt="A recorded run of the dead-man switch. The admin arms it for one minute, adds an sshd rule that locks themselves out, and sshd -t still passes. A new SSH login is refused, so nobody disarms. After the timer runs out, the status shows ROLLED BACK and the next login works again." src="assets/deadman.svg" width="880">
  </picture>
</p>

**Don't trust it? Break it.** The switch is a plain bash script, so you can try it without any agent. On a throwaway server, logged in as a user with sudo, keep this session open and run:

```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/deadman.sh
less deadman.sh                                                       # read it before running it as root
sudo install -m 755 deadman.sh /usr/local/sbin/vps-forge-deadman
sudo vps-forge-deadman arm 1                                          # roll back in one minute
echo 'AllowUsers deploy' | sudo tee /etc/ssh/sshd_config.d/50-users.conf   # you aren't "deploy"
sudo sshd -t && sudo systemctl reload ssh                             # valid config, so it's applied
```

A new login from your machine (`ssh -o ControlPath=none you@server`) is now refused, so nobody can disarm. Wait a minute: `sudo vps-forge-deadman status` in the open session says `ROLLED BACK`, `50-users.conf` is gone, and the new login works again. In real use you run `arm` before a risky change and `disarm` once a new login works. No spare server? `make deadman-systemd` runs this and more in a podman container: a broken firewall, a reboot while armed, ufw and fail2ban.

This is a design guarantee, and the benchmark can't prove it: nobody was locked out in either arm, because Opus is careful on its own. What the benchmark did measure is the near miss. Without the skill, the agent got its own admin IP banned by fail2ban in 7 of 60 runs while it worked. With the skill, that happened in none of 60.

More rules the skill follows:
- **Read before write.** On a running server it audits first, and nothing changes until you approve.
- **Secrets never pass through the chat.** Passwords and tokens are generated on the server, stored with mode 600, and sent to tools on stdin, never as arguments.
- **Versions are checked, not assumed.** OpenSSH algorithms, socket-activated SSH on Ubuntu 24.04 and fail2ban backends all differ between releases.
- **The known traps are handled**, including these:
  - cloud-init's `50-cloud-init.conf` silently re-enables passwords over a `99-` drop-in, because sshd keeps the first value it reads;
  - fail2ban finds no logs on Debian 12+, which has no `auth.log`;
  - Docker publishes ports straight past ufw.

## Grades

`audit.sh` ends with a grade from A to F. It is the worse of two values:

- **The score.** Every check has a weight (critical 8, high 4, medium 2, low 1). A pass earns all of it, a warning a quarter, a failure nothing. A needs 90 and no failure, B 75, C 60, D 40.
- **The cap.** One serious finding limits the grade, whatever the score:

| Cap | Findings |
|---|---|
| F | an account with an empty password, a second UID 0 account, root login with a password, an SSH allowlist that matches nobody, a database or its admin panel published through Docker |
| D | no firewall, no automatic security updates, SSH password login, an unsupported OS, signs of a compromise that need a look |
| C | any other Docker port published to the internet |

The last lines of the output name the check behind a cap, and [docs/checks](checks) explains each critical and high check. Without root the grade is `incomplete`.

A grade describes the settings the script can read from inside the server. It is not a penetration test: it can't see a provider firewall, application bugs or whether a backup restores. `--provider-firewall` records that you have one, without raising the grade.

`--share` (or `--share=md`) prints a card with the OS, the grade and the date, and no reason, host name, address or port.

## FAQ

<details>
<summary><b>Is it safe to let an AI agent run commands as root on my server?</b></summary>

It is safer with the skill than without it, and that is the point of it. Changes that can cut off access run inside the dead-man switch above. Config changes are committed to git in `/etc` with etckeeper, so they can be reverted. On a server that is already in production, the agent audits first and changes nothing until you approve. Still, keep your provider's snapshots and web console at hand.
</details>

<details>
<summary><b>Which key does the agent log in with? Does it keep root?</b></summary>

Yours. The agent normally runs on your machine and connects the way you do, so it gets no key of its own. If you log in as root today, it starts there, creates an admin user that holds only the key you connect with, proves that login from a new connection, and then turns off root and password logins. It keeps root login only if you say a deploy tool needs it.

Whether `sudo` asks for a password is your choice. Passwordless sudo is simpler, but then a stolen key alone gives root. With password sudo, the agent works under a temporary passwordless grant that expires on a timer after four hours, even across reboots, and it removes the grant itself as its very last step. If it ran from a cloud sandbox instead of your machine, it also removes its own IP from the firewall, fail2ban and sshd allow lists at the end. `audit.sh` flags anything left behind.
</details>

<details>
<summary><b>Will it lock the server down so hard that it gets in my way?</b></summary>

You choose how far it goes. `baseline` is keys only, root off, a default-deny firewall and fail2ban; `hardened`, the default, adds modern SSH crypto, Docker-aware firewall rules and alerts; only `paranoid` puts SSH behind a VPN or adds FIDO2. A narrow request such as "move SSH and add fail2ban" gets exactly that, plus a one-line offer of the rest. The agent asks before it changes the SSH port, turns off password login or enables automatic reboots, unless you told it to decide on its own. `SERVER.md` lists every open port and why it's open.
</details>

<details>
<summary><b>I'm not a sysadmin. Can I still use it?</b></summary>

Yes, that is who it's for. Before each change the agent says in one line what it is doing and why, and it answers properly when you ask. At the end you get `SERVER.md` on the server: what runs there, which ports are open and why, where the backups go, and how to restore them.
</details>

<details>
<summary><b>Which agents and models does it work with?</b></summary>

Any agent that loads [Agent Skills](https://agentskills.io) and can run shell commands: Claude Code, Codex, Cursor, GitHub Copilot, Gemini CLI, Antigravity, OpenCode, Windsurf, Cline, Amp, Roo Code and more. Chat apps without a shell get script mode. Claude Opus 5.5 has the full benchmark, and GLM-5.3 in ZCode a four-run spot check. Results from other agents are welcome in an issue.
</details>

<details>
<summary><b>The agent doesn't seem to use the skill. What now?</b></summary>

Stop it before it changes SSH or the firewall: without the skill there is no dead-man switch. You can tell from the work itself. With the skill loaded, the agent asks a few short questions, shows a plan, makes sure you know where your provider's web console is, and runs `vps-forge-deadman arm` before every SSH or firewall change. An SSH or firewall change without `arm` is the sure sign that the skill isn't loaded. The usual causes:
- **It was installed into another project.** Without `-g`, `npx skills add` installs into the current folder only. Reinstall with `-g`, or start the agent in that folder.
- **The session started before the install.** Agents read their skill list when a session starts, so open a new one.
- **Claude Code plugin:** check that `vps-forge` is installed and enabled in `/plugin`.
- **Claude.ai and Claude Desktop:** the skill must be switched on under Customize → Skills, and code execution must be on under Settings → Capabilities.
- **The request didn't sound like server work.** Name it: "use the vps-forge skill to harden 203.0.113.10".
</details>

<details>
<summary><b>Which servers?</b></summary>

Debian 12 and 13, and Ubuntu 22.04, 24.04 and 26.04, on any provider: Hetzner, DigitalOcean, Vultr, Linode, OVH, AWS (EC2 and Lightsail), Oracle Cloud, or a box under your desk, on x86 or ARM. It knows the traps of each, such as Oracle Cloud's built-in `iptables` reject rule. The agent works from your machine over SSH. RHEL-family servers (Rocky, Alma, Fedora) are out of scope: the skill stops and says so rather than apply Debian tooling to them.
</details>

<details>
<summary><b>Does it cost anything?</b></summary>

The skill is free: MIT-licensed, with no account and no paid tier. Your agent's usage goes up, though. In the benchmark, a run with the skill cost a median $1.87 at API list prices, against $0.62 without it, because the agent does more and verifies every step. On a subscription plan, that shows up as more of your usage limit.
</details>

<details>
<summary><b>What if I get locked out anyway?</b></summary>

Wait for the timer: an armed dead-man switch rolls the change back on its own, after 5 minutes by default and 10 for longer changes. From the provider's console, `vps-forge-deadman status` shows when. If the server was rebooted in between, the rollback runs at boot. If you still can't get in, check your provider's firewall in its web panel: the switch can't roll that back. Then open your provider's web console (VNC or serial) and run `vps-forge-deadman restore`, or revert the last etckeeper commit in `/etc`.
</details>

<details>
<summary><b>How do I update or remove it?</b></summary>

**Update the skill:** `npx skills update -g vps-forge` (without `-g` for a project install), `claude plugin update vps-forge@vps-forge` for the Claude Code plugin, `gh skill update vps-forge`, or upload the new zip.

**Remove the skill:** `npx skills remove -g vps-forge`, `claude plugin uninstall vps-forge@vps-forge`, or delete the folder. This changes nothing on your servers: the hardening stays, which is the point.

**Undo it on a server:** every change is a commit in `/etc` (`sudo git -C /etc log`), so you can see and revert each one. The files it adds carry `vps-forge` in their name; `sudo find /etc /usr/local /var/lib -name '*vps-forge*'` lists them. The exceptions are `/usr/local/bin/vps-notify`, `/etc/restic/` and one `pam_exec` line in `/etc/pam.d/sshd`. `install-alerts.sh --uninstall` removes the alerts cleanly. Packages it installed, such as fail2ban, restic or Caddy, come off with `apt purge`. Remove SSH and firewall files inside the dead-man switch, like any other risky change.
</details>

<details>
<summary><b>Does it phone home?</b></summary>

No. The skill and its scripts have no telemetry. Alerts go only to the ntfy topic, Telegram chat or webhook you configure. The outside-in scan runs from your own machine, and `ssh-audit` is opt-in.
</details>

<details>
<summary><b>Can I use the scripts without an AI agent?</b></summary>

Yes. `audit.sh` is a standalone, read-only audit:

```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # read it before running anything as root
sudo bash audit.sh     # read-only; --json for machine output
```

`deadman.sh`, `external-check.sh` and `install-alerts.sh` work on their own as well. Each one has a `--help`. Releases from v1.2.0 on carry signed build provenance: `gh attestation verify audit.sh -R mountain-beaver/vps-forge` proves that a downloaded script came from this repository's release workflow.
</details>

## Contributing

Issues and pull requests are welcome, especially distro edge cases, provider quirks, and benchmark runs with other agents. [CONTRIBUTING.md](../CONTRIBUTING.md) explains the setup: `make test` runs in seconds without root, and `make ci` runs every container suite. Found a way the skill could lock someone out or leave a server weaker? Please report it privately, as [SECURITY.md](../SECURITY.md) describes.

If vps-forge saved you an evening or a server, a star helps other people find it.
