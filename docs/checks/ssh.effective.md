# ssh.effective

- **Severity:** critical
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; WARN/FAIL adds full weight to the denominator)

## What is checked

As root, `audit.sh` validates the OpenSSH server configuration with `sshd -t` and reads the effective configuration with `sshd -T` (falling back to `sshd -T -C ...` when `Match LocalPort` or `Match LocalAddress` is present).

- `FAIL`: `sshd -t` rejects the configuration.
- `WARN`: `sshd -t` succeeds, but `sshd -T` cannot evaluate the config (all dependent `ssh.*` checks are skipped).
- `SKIP`: not running as root, or `/run/sshd` does not exist (for example an idle socket-activated `ssh.socket`). On a root run, a skipped or unevaluated critical check prevents grade `A`.

## Why it matters

An invalid `sshd` configuration does not kill an already-running daemon immediately, but the next SSH reload, package upgrade, or reboot fails to start `sshd` and locks you out of the server. When `sshd -T` cannot be evaluated, `audit.sh` cannot verify root login, password auth, or allowlist rules.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Inspect the exact error without restarting SSH:
   ```bash
   sudo sshd -t
   ```
2. Arm the dead-man switch before editing:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
3. Fix the invalid directive or drop-in under `/etc/ssh/sshd_config` or `/etc/ssh/sshd_config.d/`, confirm `sudo sshd -t` exits 0, and reload with `sudo systemctl reload ssh`.
4. Test from a **new, unmultiplexed** connection and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```
5. If `/run/sshd` is missing on an idle socket-activated host, open one SSH connection and re-run `audit.sh`.

See [references/ssh.md](../../skills/vps-forge/references/ssh.md) and [references/troubleshooting.md](../../skills/vps-forge/references/troubleshooting.md).

## Exceptions

If OpenSSH server is not installed at all, `audit.sh` reports `INFO ssh.present` instead of `ssh.effective`.
