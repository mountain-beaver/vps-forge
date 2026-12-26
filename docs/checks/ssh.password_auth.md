# ssh.password_auth

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

From `sshd -T`, `audit.sh` reads `PasswordAuthentication` and `AuthenticationMethods`.

- `PASS`: `PasswordAuthentication no`.
- `INFO`: `PasswordAuthentication yes`, but `AuthenticationMethods` requires `publickey` in every alternative (either `publickey,password` 2FA or `publickey` overriding it).
- `FAIL` (cap D): `PasswordAuthentication yes` without `AuthenticationMethods` requiring a key. When a file such as `/etc/ssh/sshd_config.d/50-cloud-init.conf` sets it, `audit.sh` names that file.

## Why it matters

With password authentication enabled on SSH, automated scanners continuously brute-force usernames and passwords. One weak or reused password exposes shell access.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Ensure your admin user has a working SSH key before disabling passwords.
2. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
3. Put `PasswordAuthentication no` (and `KbdInteractiveAuthentication no`, `AuthenticationMethods publickey`) in `/etc/ssh/sshd_config.d/00-vps-forge.conf`. The `00-` prefix matters because OpenSSH keeps the first value it reads, beating `50-cloud-init.conf`.
4. Validate with `sudo sshd -t`, verify `sudo sshd -T | grep -i passwordauthentication` prints `no`, and reload with `sudo systemctl reload ssh`.
5. Test login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md) and [references/troubleshooting.md](../../skills/vps-forge/references/troubleshooting.md).

## Exceptions

If you intentionally require two-factor SSH using `AuthenticationMethods publickey,password`, `PasswordAuthentication yes` is required by OpenSSH and `audit.sh` reports `INFO` instead of `FAIL`.
