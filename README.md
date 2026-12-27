<p align="center"><sub><b>English</b> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ru.md">Русский</a></sub></p>

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/title-dark.svg">
  <img src="docs/assets/readme/title-light.svg" width="100%" alt="vps-forge. Your AI secures your VPS. Locked out? It rolls back. An orange cat leaps between server racks to grab a key.">
</picture></p>

<p align="center">
  <a href="https://github.com/mountain-beaver/vps-forge/releases/latest"><img alt="Latest version" src="https://img.shields.io/github/v/release/mountain-beaver/vps-forge?style=flat-square&amp;labelColor=111632&amp;color=ea5227&amp;label=version"></a>
  <a href="https://github.com/mountain-beaver/vps-forge/actions/workflows/ci.yml"><img alt="CI status" src="https://img.shields.io/github/actions/workflow/status/mountain-beaver/vps-forge/ci.yml?branch=main&amp;style=flat-square&amp;labelColor=111632&amp;label=CI"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-0b7879?style=flat-square&amp;labelColor=111632"></a>
  <img alt="Debian 12, 13" src="https://img.shields.io/badge/Debian-12%20%7C%2013-335384?style=flat-square&amp;labelColor=111632">
  <img alt="Ubuntu 22.04, 24.04, 26.04" src="https://img.shields.io/badge/Ubuntu-22.04%20%7C%2024.04%20%7C%2026.04-335384?style=flat-square&amp;labelColor=111632">
</p>

**vps-forge** is a free skill that teaches Claude Code, Codex, Cursor, Copilot and Gemini CLI to set up and secure a Debian or Ubuntu server. If an SSH or firewall change locks you out, **the server undoes it after 5 minutes.**

**Press start** · Node.js 22.20+ · [Other ways to install](docs/guide.md#quick-start)

```bash
npx skills add mountain-beaver/vps-forge -g
```

Then tell your agent what you want:

> Make this a production server for my Docker app, with HTTPS, backups and phone alerts.

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/map-mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/map-mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-dark.svg">
  <img src="docs/assets/readme/map-light.svg" width="100%" alt="World map. SSH keys, firewall, fail2ban, updates, Docker, HTTPS, backups and phone alerts lead to a production server.">
</picture></p>

Ask for the whole route or a single stop: "Move SSH to port 2222 and add fail2ban. Nothing else." [More examples](docs/guide.md#what-you-say-what-you-get)

## Locked out? The server continues without you

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/continue-mobile.svg">
  <img src="docs/assets/readme/continue.svg" width="100%" alt="Permission denied: the cat falls. The timer counts down from 05:00, the server restores the saved settings, and the cat is back at the checkpoint, logged in as admin.">
</picture></p>

Before a risky SSH or firewall change, the agent saves the settings and starts a timer **on the server**. If a fresh login works, the agent stops the timer. If it doesn't, the server puts the old settings back by itself.

[How the rollback works](docs/guide.md#every-risky-change-has-an-automatic-undo) · [A recorded lockout and rescue](docs/assets/deadman-demo.json)

## Same AI, with and without the skill

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/scores-mobile.svg">
  <img src="docs/assets/readme/scores.svg" width="100%" alt="High scores, 60 runs each. Firewall on: 46 without the skill, 60 with it. Clean SSH scan: 4 and 60. Own admin IP banned: 7 and 0.">
</picture></p>

<sub>Claude Opus 5.5 on real VMs with a pre-release build. The author also wrote the checks, and about 70% of the score gap comes from checks that match the skill's defaults. <a href="docs/bench/method.md">Method and limits</a></sub>

## What grade is your server?

Find out from A to F, without any AI. The script only reads, it changes nothing.

```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # read it first
sudo bash audit.sh
```

[What the grades mean](docs/guide.md#grades)

## Before you play

> [!IMPORTANT]
> The skill works as root. Take a provider snapshot and find your recovery console first. The timer can't undo changes in your provider's own firewall.

[Guide](docs/guide.md) · [Settings](docs/server.md) · [What the agent reads](skills/vps-forge/SKILL.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT](LICENSE)
