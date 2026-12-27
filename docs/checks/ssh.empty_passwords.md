# ssh.empty_passwords

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

From `sshd -T`, `audit.sh` checks whether `PermitEmptyPasswords` evaluates to `yes`. If so, it reports `FAIL`.

## Why it matters

`PermitEmptyPasswords yes` instructs OpenSSH to accept logins for any account whose password is empty. Even when password authentication is off today, leaving this directive enabled removes a safety barrier if password auth is ever re-enabled.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
2. Set `PermitEmptyPasswords no` in `/etc/ssh/sshd_config.d/00-vps-forge.conf` (ahead of any cloud-init drop-in).
3. Validate with `sudo sshd -t`, confirm `sudo sshd -T | grep -i permitemptypasswords`, and reload with `sudo systemctl reload ssh`.
4. Test login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md).

## Exceptions

There are no safe exceptions for `PermitEmptyPasswords yes` on a server.
