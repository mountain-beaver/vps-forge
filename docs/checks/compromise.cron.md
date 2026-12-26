# compromise.cron

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

`audit.sh` scans `/etc/crontab`, `/etc/cron.d/*`, `/etc/cron.hourly/*`, `/etc/cron.daily/*`, and `/var/spool/cron/crontabs/*` for non-comment patterns that pipe `curl` or `wget` directly into a shell (`sh`, `bash`, `dash`, `zsh`) or run `base64 -d` / `base64 --decode`. Any match reports `FAIL` with an instruction to investigate.

## Why it matters

Scheduled download-and-execute or base64-decoding cron jobs are a common persistence heuristic, and even when added intentionally they fetch and run unverified remote code as a privileged user on a schedule. Note that this check is a heuristic to investigate, not proof of compromise on its own.

## How to fix

1. Inspect the reported cron file(s) and check file ownership, modification time, and `git -C /etc log` (if etckeeper is installed).
2. If you did not create the job, stop hardening, preserve a provider snapshot, and follow the investigation and containment steps in [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).
3. If the job is legitimate automation you own, replace the `curl | sh` or `base64 -d` pipeline with a pinned local script under `/usr/local/sbin/` with verified checksums or packaged software.

See [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).

## Exceptions

A legitimate admin script that decodes benign base64 data in a cron entry can trigger this heuristic. Move the logic into a versioned script file instead of inline cron commands so the cron table stays auditable.
