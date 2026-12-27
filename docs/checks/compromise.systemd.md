# compromise.systemd

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

`audit.sh` scans locally installed systemd units, timers, and drop-ins under `/etc/systemd/system`, `/etc/systemd/user`, `/usr/local/lib/systemd`, and `/root/.config/systemd` for patterns that pipe `curl` or `wget` into a shell (`sh`, `bash`, `dash`, `zsh`) or run `base64 -d` / `base64 --decode`. Package-managed units under `/lib` are excluded. Matches report `FAIL` and instruct you to investigate.

## Why it matters

Systemd units that download and execute remote scripts or decode obfuscated base64 blobs are a common persistence heuristic, and even when intentional they run unverified code with service privileges. This is a heuristic to investigate, not proof of compromise on its own.

## How to fix

1. Inspect the flagged unit files (`systemctl cat <unit>`), their timestamps, and `git -C /etc log` if etckeeper is enabled.
2. If the unit is unexpected, stop hardening, preserve a provider snapshot, and follow [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).
3. If the unit is your own automation, replace the inline download-and-execute or base64 pipeline with a local script installed under `/usr/local/sbin/` with fixed permissions.

See [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).

## Exceptions

Custom units that decode non-executable base64 configuration data inline can match this regex. Move such commands into a dedicated script file invoked by `ExecStart`.
