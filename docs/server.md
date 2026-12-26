# Server configuration

You rented a VPS, and your agent can already SSH into it and get your app running. What it usually skips is the part you'd only notice later: SSH crypto that fails a scan, a firewall that was never turned on, fail2ban that bans nobody, no alert when someone logs in. Or it tests its own login too eagerly and gets your IP banned.

vps-forge teaches the agent to do the whole job, in the right order, with a safety net under every risky step. The server ends up locked down, backed up, monitored and documented, and every change to SSH, the firewall, sudo or PAM rolls itself back unless you can still log in.

## What you end up with

| Area | On the finished server |
|---|---|
| **Access** | An admin user that holds only your key. Root and password logins are off, `AllowGroups` is set, and SSH crypto is modern and version-aware, so `ssh-audit` finds no failures. Its one warning is expected: classic curve25519 stays for older clients, and the paranoid level removes it. |
| **Firewall** | ufw, default deny, with IPv4 and IPv6 matched. Docker-published ports are covered too, and your own IP always gets through first. |
| **Intrusion** | fail2ban with the systemd backend and a recidive jail, with your IP on its ignore list before it ever starts. CrowdSec at the paranoid level. |
| **Updates** | Unattended security updates, also for the vendor repositories it adds (Caddy, Tailscale, CrowdSec, and Docker if you agree), needrestart, and an optional reboot window. |
| **Web and apps** | Docker bound to localhost, Caddy or nginx with TLS and security headers, and database and worker profiles. |
| **Backups** | restic to a second volume or object storage, on a timer, with a restore test that has to pass. Postgres, MySQL and SQLite are dumped first, never copied live. |
| **Alerts** | Phone alerts on SSH logins and health problems, with de-duplication and a heartbeat. |
| **Day to day** | A status motd, `/etc` under git with etckeeper, and a `SERVER.md` that explains every open port. A cloud-init export lets your next server come out identical. |

<details>
<summary>Levels and profiles</summary>

| | **baseline** | **hardened** (default) | **paranoid** |
|---|---|---|---|
| SSH | keys only, no root, `AllowGroups` | + modern KEX and ciphers (post-quantum first), ed25519 host key, `ssh-audit` without failures | + post-quantum KEX only, FIDO2 or TOTP, SSH only through a VPN |
| Firewall | default deny | + IPv6 parity, Docker rules, provider firewall | + Cloudflare-only web, egress review |
| Intrusion | fail2ban | + recidive | CrowdSec |
| Updates | unattended security updates | + needrestart, Livepatch | + reboot window |
| Backups | restic and a tested restore | + deletion-resistant repository, weekly check | + a second off-site repository |
| Alerts | uptime check | + phone alerts, heartbeat | + digests |

Profiles combine with any level: `web`, `docker`, `vpn`, `db`, `worker`, `game`.
</details>

## What's inside

```
skills/vps-forge/
├── SKILL.md              workflow, safety rules, levels, definition of done
├── references/           one file per phase, loaded only when needed
├── assets/               validated templates: sshd, sysctl, fail2ban, apt, Docker, Caddy,
│                         restic, Cloudflare sync, motd, SERVER.md, cloud-init
└── scripts/
    ├── audit.sh          read-only audit: 70+ checks, score, JSON
    ├── deadman.sh        snapshot and automatic rollback for SSH, keys, firewall, sudo and PAM
    ├── external-check.sh outside-in check from your machine: ports, SSH auth, TLS, ssh-audit
    └── install-alerts.sh vps-notify: ntfy, Telegram or webhook alerts
```

Every template is checked in CI by the tool that reads it (`sshd -t`, `fail2ban-client -t`, `caddy validate`, `cloud-init schema`, `systemd-analyze verify`, `dockerd --validate`), on Debian 12/13 and Ubuntu 22.04/24.04/26.04. `audit.sh` is tested against known good and bad servers, with a checksum that proves it changes nothing. The dead-man rollback is tested in CI on a real systemd: arm, break SSH or the firewall, wait, and check that everything came back, also across a reboot.
