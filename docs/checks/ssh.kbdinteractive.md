# ssh.kbdinteractive

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

From `sshd -T`, `audit.sh` inspects `KbdInteractiveAuthentication` (or `ChallengeResponseAuthentication` on older OpenSSH), `UsePAM`, and `AuthenticationMethods`.

- `PASS`: keyboard-interactive is `no`, or `AuthenticationMethods` requires `publickey` in every alternative (such as `publickey,keyboard-interactive` 2FA).
- `FAIL` (cap D): keyboard-interactive is `yes`, `UsePAM` is `yes`, and `AuthenticationMethods` does not require a key.
- `WARN`: keyboard-interactive is `yes` with `UsePAM no`.

## Why it matters

With `UsePAM yes` (the default on Debian and Ubuntu), `KbdInteractiveAuthentication yes` lets clients authenticate with a Unix password through PAM even when `PasswordAuthentication no` is set.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Confirm your key-based admin login works before changing SSH auth.
2. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
3. In `/etc/ssh/sshd_config.d/00-vps-forge.conf`, set:
   ```
   KbdInteractiveAuthentication no
   AuthenticationMethods publickey
   ```
4. Validate with `sudo sshd -t`, confirm effective values with `sudo sshd -T | grep -Ei '^(kbdinteractiveauthentication|authenticationmethods) '`, and reload with `sudo systemctl reload ssh`.
5. Test login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md).

## Exceptions

For TOTP two-factor authentication (key + verification code), keep `KbdInteractiveAuthentication yes` paired with `AuthenticationMethods publickey,keyboard-interactive` (comma, not space) and PAM configured for `pam_google_authenticator.so` without `@include common-auth`. `audit.sh` passes that configuration automatically.
