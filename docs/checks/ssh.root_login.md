# ssh.root_login

- **Severity:** critical
- **Grade cap on FAIL:** F
- **Guardrail:** no

## What is checked

From `sshd -T`, `audit.sh` reads `PermitRootLogin` together with the effective password and keyboard-interactive settings (`PasswordAuthentication`, `KbdInteractiveAuthentication`, `UsePAM`, and `AuthenticationMethods`), and also checks `Match` blocks for `user=root`.

- `PASS`: `PermitRootLogin no`, or `PermitRootLogin prohibit-password`/`without-password` under the `paas` profile.
- `WARN`: `PermitRootLogin prohibit-password`/`without-password` under the `default` profile, or `PermitRootLogin yes` when password and keyboard-interactive login are disabled (or `AuthenticationMethods` requires `publickey`).
- `FAIL` (cap F): `PermitRootLogin yes` while password or keyboard-interactive (with `UsePAM yes`) login is effectively enabled without requiring a public key.

## Why it matters

Allowing `root` to log in with a password exposes the highest-privilege account on the host to brute-force and credential-stuffing attacks. Even with keys only, `root` login bypasses per-user audit trails and `sudo` separation unless a deploy panel specifically requires it.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. First create a non-root admin user with an SSH key and verified `sudo` access, and add that user to `sshusers`.
2. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
3. In `/etc/ssh/sshd_config.d/00-vps-forge.conf` (named `00-` so it sorts ahead of `50-cloud-init.conf`), set:
   ```
   PermitRootLogin no
   PasswordAuthentication no
   KbdInteractiveAuthentication no
   AuthenticationMethods publickey
   ```
4. Validate with `sudo sshd -t`, confirm effective values with `sudo sshd -T | grep -Ei '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|authenticationmethods) '`, and reload with `sudo systemctl reload ssh`.
5. Test admin login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md) and [references/paas.md](../../skills/vps-forge/references/paas.md).

## Exceptions

Deploy panels and tools such as Coolify, Dokploy, CapRover, and Kamal (default config) log in as `root` by SSH key. On those hosts use `PermitRootLogin prohibit-password` with `root` in `sshusers` and passwords disabled; `audit.sh` auto-detects these panels (or accepts `--profile=paas`) and passes `prohibit-password`.
