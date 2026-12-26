# updates.unattended

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

`audit.sh` verifies that the `unattended-upgrades` package is installed, that `APT::Periodic::Unattended-Upgrade` and `APT::Periodic::Update-Package-Lists` are enabled via `apt-config dump`, and (when systemd is running) that `apt-daily.timer` and `apt-daily-upgrade.timer` are neither disabled nor masked.

- `PASS`: installed, both periodic settings set to `1` or `always`, and both timers enabled.
- `WARN`: enabled, but running less often than daily (interval > 1 day).
- `FAIL` (cap D): package missing, either periodic setting off/unset, or either apt timer disabled/masked.

## Why it matters

Without automated security updates and fresh package lists, newly disclosed vulnerabilities in OpenSSH, OpenSSL, the kernel, and system libraries remain unpatched until someone remembers to update by hand.

## How to fix

1. Install `unattended-upgrades` (and `needrestart` if desired):
   ```bash
   sudo DEBIAN_FRONTEND=noninteractive apt-get update
   sudo DEBIAN_FRONTEND=noninteractive apt-get install -y unattended-upgrades
   ```
2. Write `/etc/apt/apt.conf.d/20auto-upgrades`:
   ```
   APT::Periodic::Update-Package-Lists "1";
   APT::Periodic::Unattended-Upgrade "1";
   APT::Periodic::AutocleanInterval "7";
   ```
3. Ensure both timers are unmasked and active:
   ```bash
   sudo systemctl unmask apt-daily.timer apt-daily-upgrade.timer
   sudo systemctl enable --now apt-daily.timer apt-daily-upgrade.timer
   ```
4. Verify with `sudo unattended-upgrade --dry-run --debug`.

See [references/base.md](../../skills/vps-forge/references/base.md).

## Exceptions

Hosts updated exclusively through an immutable image pipeline (where instances are replaced regularly from freshly patched images) or an external configuration-management patch schedule may disable in-place unattended upgrades deliberately; document the patch process in `SERVER.md`.
