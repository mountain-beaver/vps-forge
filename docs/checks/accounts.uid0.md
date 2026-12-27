# accounts.uid0

- **Severity:** critical
- **Grade cap on FAIL:** F
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

`audit.sh` reads `/etc/passwd` and looks for any account with UID `0` whose username is not `root`. If any such account exists, the check reports `FAIL`.

## Why it matters

Linux grants full superuser privileges by UID, not by username. A second UID 0 account has unrestricted root access outside normal `root` and `sudo` controls, and is frequently used as an unauthorized persistence account.

## How to fix

First investigate how the extra UID 0 account appeared. If you did not create it intentionally, treat the host as potentially tampered with and follow the response procedure in [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md) before making changes.

If it was created intentionally and is no longer needed, remove it or give the user a normal non-zero UID and `sudo` membership instead:

```bash
sudo awk -F: '$3==0{print $1, $3, $7}' /etc/passwd
# Only after confirming the account is not needed and preserving evidence if unexpected:
sudo userdel <user>
```

See [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md) and [references/ssh.md](../../skills/vps-forge/references/ssh.md).

## Exceptions

There are no standard exceptions on Debian or Ubuntu. Administrative users should use a regular UID with `sudo` rather than sharing UID 0.
