# ssh.authmethods

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

From `sshd -T`, `audit.sh` reads `AuthenticationMethods`. In OpenSSH, spaces separate alternative chains (OR) and commas separate required methods inside a chain (AND). If `AuthenticationMethods` is set to a non-`any` value and at least one space-separated alternative does not include `publickey` (for example `publickey keyboard-interactive`), this check reports `FAIL`.

## Why it matters

Writing a space instead of a comma in `AuthenticationMethods` turns intended two-factor authentication into an OR alternative, allowing login without an SSH key.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
2. Set `AuthenticationMethods publickey` (or `AuthenticationMethods publickey,keyboard-interactive` for key + TOTP 2FA) in `/etc/ssh/sshd_config.d/00-vps-forge.conf` so every alternative includes `publickey`.
3. Validate with `sudo sshd -t` and reload with `sudo systemctl reload ssh`.
4. Test login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md).

## Exceptions

There are no safe exceptions for an `AuthenticationMethods` value that offers a non-key alternative on an internet-facing SSH server.
