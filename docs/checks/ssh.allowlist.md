# ssh.allowlist

- **Severity:** critical
- **Grade cap on FAIL:** F
- **Guardrail:** no

## What is checked

From `sshd -T`, `audit.sh` reads `AllowUsers`, `AllowGroups`, `DenyUsers`, and `DenyGroups`.

- If neither `AllowUsers` nor `AllowGroups` is set, the check reports `WARN`.
- If an allowlist is set, `audit.sh` checks that at least one existing account with a real login shell (not `nologin`/`false`), not blocked by `PermitRootLogin no`, and not excluded by unconditional `DenyUsers`/`DenyGroups` patterns matches the allowlist.
- If zero valid accounts match (for example an empty group or a misspelled username), the check reports `FAIL` because nobody can log in over SSH.
- Wildcard-only allowlists report `INFO`.

## Why it matters

An allowlist that matches no usable account is an immediate SSH lockout on the next connection or reload. Without any allowlist at all, every account with a key (including service or forgotten cloud accounts) can log in.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Keep your current SSH session open and arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
2. Create the `sshusers` group and add your admin user (and `root` only if a deploy panel or deploy key requires root key login):
   ```bash
   sudo groupadd -f sshusers
   sudo usermod -aG sshusers <admin>
   ```
3. Set `AllowGroups sshusers` in `/etc/ssh/sshd_config.d/00-vps-forge.conf`, validate with `sudo sshd -t`, and reload with `sudo systemctl reload ssh`.
4. Test login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```
   (Under password sudo without a temporary grant, test `sudo -n -v` from the new session and disarm from your existing root session.)

See [references/ssh.md](../../skills/vps-forge/references/ssh.md) and [references/paas.md](../../skills/vps-forge/references/paas.md).

## Exceptions

If an allowlist uses wildcard patterns (`AllowUsers adm*`), `audit.sh` cannot statically confirm a matching account and reports `INFO`; verify manually that your admin account matches.
