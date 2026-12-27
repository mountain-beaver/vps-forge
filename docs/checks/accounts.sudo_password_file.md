# accounts.sudo_password_file

- **Severity:** high
- **Grade cap on FAIL:** none (emits `WARN` only)
- **Guardrail:** yes (PASS does not add points; WARN adds full weight to the denominator)

## What is checked

`audit.sh` searches `/home` and `/root` (up to depth 2) for any regular file named `SUDO-PASSWORD`. When found, it emits `WARN`.

## Why it matters

During initial setup, `vps-forge` may write a generated sudo password into `~/SUDO-PASSWORD` for hand-off so the secret never passes through chat. If that file stays on disk, anyone who compromises the admin SSH key can read the password and gain root immediately, defeating password-protected sudo.

## How to fix

1. Save the password into your password manager and verify it works with `sudo -v`.
2. Delete the file from the server:
   ```bash
   rm -f ~/SUDO-PASSWORD
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md).

## Exceptions

None after initial hand-off. The file is meant to exist only until the user copies the password offline.
