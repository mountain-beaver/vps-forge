<p align="center"><sub><b>English</b> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ru.md">Русский</a></sub></p>

# vps-forge

Give Claude Code, Codex or Cursor a **VPS hardening skill for Debian and Ubuntu**. If a new SSH login fails after a change, the server rolls it back on a timer.

**Install** · Node.js 22.20+ · [Other options](docs/guide.md#quick-start)

```bash
npx skills add \
  mountain-beaver/vps-forge -g
```

## Run a read-only audit on the server without AI

<!-- audit-example:start -->
```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # read it before running anything as root
sudo bash audit.sh     # read-only; --json for machine output
```

```text
EXPOSURE
  FAIL  exposure.docker_db  container 'db' publishes 0.0.0.0:5432->5432/tcp … on all
        interfaces (database or DB admin panel); Docker bypasses ufw. …
…
Grade: F (capped at F by exposure.docker_db) · Score: 54/100
```

Excerpt from a test VM: Ubuntu 24.04 with a published Postgres container. Add `--share` for a card with only the OS, grade and date. [What the grades mean](docs/guide.md#grades)
<!-- audit-example:end -->

## What if SSH refuses a new login?

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/scene-dark.svg">
  <img src="docs/assets/scene-light.svg" width="100%" alt="SSH validation passes, but a fresh login is denied. After one minute the server rolls back the edit and the admin logs in again.">
</picture></p>

**[Recorded SSH demo](docs/assets/deadman-demo.json) · excerpts**. The test script set `AllowUsers deploy`. SSH accepted the config but refused the admin. A one-minute rollback restored access.

Before editing SSH, firewall rules, sudo or PAM, the agent saves the configuration and starts a **5-minute timer** by default. It validates the edit and cancels the timer only after a fresh login succeeds. [How rollback works](docs/guide.md#every-risky-change-has-an-automatic-undo)

## How often did the agent ban its own admin IP?

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/bans-dark.svg">
  <img src="docs/assets/bans-light.svg" width="100%" alt="Each square is a run, grouped by outcome. Seven admin IP bans without the skill and none with it.">
</picture></p>

**7 of 60 runs without the skill, 0 of 60 with it. Neither group lost access.** Claude Opus 5.5 ran on real VMs with and without a pre-release build. No released version has been benchmarked.

The author wrote the judge. Checks matching the skill’s defaults account for about 70% of the overall score gap.

| Check | Without | With skill |
|---|---:|---:|
| Firewall active | 46/60 | 60/60 |
| `ssh-audit` no failures | 4/60 | 60/60 |

Warnings are allowed. [Methods and limits](docs/bench/method.md) · [Raw results](docs/bench/results.json)

## Start a new agent session

> Use vps-forge to audit my VPS. Change nothing. Show me what you would fix first.

**Before approving edits**, take a provider snapshot and locate the recovery console. The timer cannot undo provider firewall changes. Stop if your agent edits SSH or the firewall without running `vps-forge-deadman arm` first.

## What to ask next

- **New VPS** · Deploy my Docker app with HTTPS, backups and phone alerts.
- **Existing server** · Move SSH to port 2222 and add fail2ban. Nothing else.
- **Private access** · Allow SSH only through Tailscale.

[More examples](docs/guide.md#what-you-say-what-you-get) · [Configuration and profiles](docs/server.md) · [FAQ and recovery](docs/guide.md#faq)

## Project

[Agent instructions](skills/vps-forge/SKILL.md) · [Contributing](CONTRIBUTING.md) · [Report a security issue privately](SECURITY.md)

## License

[MIT](LICENSE). The skill makes changes to servers as root. It is built to be careful, but you are responsible for your systems: keep snapshots and console access, and read what it runs.
