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

**Your AI agent can log in to your server. vps-forge teaches it what to do there.**

You rent a Debian or Ubuntu server and ask Claude Code, Codex, Cursor, Copilot or Gemini CLI to set it up. With this free skill the agent follows a tested plan: it closes what should be closed, sets up updates, HTTPS, backups and alerts, and checks its own work. If one of its SSH or firewall changes locks you out, **the server undoes it after 5 minutes.**

**Press start** · Node.js 22.20+ · [Other ways to install](docs/guide.md#quick-start)

```bash
npx skills add mountain-beaver/vps-forge -g
```

Then tell your agent what you want:

> Make this a production server for my Docker app, with HTTPS, backups and phone alerts.

## What happens next

1. The agent asks up to four short questions: what the server is for, how strict to be, where to send alerts and backups.
2. It checks the server without changing anything, gives it a grade from A to F and shows you a plan.
3. It works through the plan step by step and says what it changes and why.
4. It tests the result from outside, and you get a report: the grade before and after, how to log in, and what is left for you to do.

[Watch a real run](docs/guide.md#see-it-work)

## What it sets up

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/map-mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/map-mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-dark.svg">
  <img src="docs/assets/readme/map-light.svg" width="100%" alt="World map. SSH keys, firewall, fail2ban, updates, Docker, HTTPS, backups and phone alerts lead to a production server.">
</picture></p>

| Stop | On your server afterwards |
|---|---|
| **SSH keys** | You log in with your key as a normal admin user. Root and password logins are off, so guessing passwords gets nobody in. |
| **Firewall** | Every port is closed except the ones you need, on IPv4 and IPv6. That includes ports Docker would open past the firewall. |
| **fail2ban** | Addresses that keep failing to log in get banned. Yours goes on the ignore list first. |
| **Updates** | Security updates install themselves. |
| **Docker** | Your containers sit behind the web server. Databases aren't open to the internet. |
| **HTTPS** | Caddy or nginx serves your domain with a certificate that renews itself. |
| **Backups** | An encrypted copy goes to another disk or cloud storage every day. The agent restores from it once to prove it works. |
| **Phone alerts** | ntfy, Telegram or a webhook tells you about SSH logins, failed services, a full disk or a failed backup. |
| **Production server** | A `SERVER.md` file on the server explains every open port and how to restore. |

**Works on** Debian 12 and 13, Ubuntu 22.04, 24.04 and 26.04, new servers and running ones. **Not for** Fedora or RHEL, Kubernetes nodes, Proxmox, or hosting without root.

## Ask for all of it, or one thing

| You say | The agent does |
|---|---|
| "Audit my server. Change nothing." | A report with the worst problems first, and a plan. |
| "Move SSH to port 2222 and add fail2ban. Nothing else." | Exactly that, and one line about what else it noticed. |
| "SSH only through Tailscale." | Closes public SSH, but only after a login through Tailscale works. |
| "Is my server hacked?" | Looks for signs of a break-in. If it finds any, it stops and helps you rebuild. |
| "Get this VPS ready for Coolify." | The same protection, with the access and ports Coolify needs left open. |

[More examples](docs/guide.md#what-you-say-what-you-get)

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
