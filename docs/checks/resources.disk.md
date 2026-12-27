# resources.disk

- **Severity:** high
- **Grade cap on FAIL:** none
- **Guardrail:** yes (PASS does not add points; WARN/FAIL adds full weight to the denominator)

## What is checked

`audit.sh` checks disk usage across real mounted filesystems (`df -P`, excluding `tmpfs`, `devtmpfs`, `squashfs`, `overlay`, and `efivarfs`):

- `< 85%`: `PASS` (not added to score as a guardrail).
- `85%` to `94%`: `WARN`.
- `>= 95%`: `FAIL`.

## Why it matters

A full root or data filesystem breaks package upgrades, database writes, journal logging, TLS certificate renewals, and SSH/systemd state updates, and can prevent services or the server itself from recovering on reboot.

## How to fix

1. Find the largest directories and logs:
   ```bash
   df -h
   sudo du -xhd 1 /var | sort -h
   sudo journalctl --disk-usage
   ```
2. Common safe cleanups:
   - Cap and vacuum systemd journals (`SystemMaxUse=500M` in `/etc/systemd/journald.conf.d/10-vps-forge.conf`, then `sudo journalctl --vacuum-size=500M`).
   - Enable Docker log rotation (`"log-driver": "local"` with `max-size` and `max-file`) and prune unused images/build cache (`docker image prune -af --filter "until=168h"`).
   - Remove unused apt cache (`sudo apt-get clean`).
3. If real application data has outgrown the volume, resize the disk at your provider and grow the filesystem.

See [references/base.md](../../skills/vps-forge/references/base.md) and [references/docker.md](../../skills/vps-forge/references/docker.md).

## Exceptions

Read-only archive mounts or small `/boot` partitions that are intentionally near capacity should be reviewed; keep `/` and `/var` comfortably below 85%.
