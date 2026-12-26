# ssh.match

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; WARN/FAIL adds full weight to the denominator)

## What is checked

When `Match` blocks exist in `/etc/ssh/sshd_config` or `/etc/ssh/sshd_config.d/*.conf`, `audit.sh` evaluates `sshd -T -C ...` for an outside address (`203.0.113.1`) on the server's listening SSH ports as a generic user, `root`, and real accounts with login shells (plus explicit `AllowUsers` entries).

- `FAIL` (cap D): a `Match` block re-enables password login or keyboard-interactive+UsePAM login without requiring a key, or re-enables `PermitRootLogin yes` with passwords enabled (which also triggers `FAIL ssh.root_login`, cap F).
- `WARN`: `sshd -T -C` could not evaluate the `Match` blocks, or a `Match` block enables `PermitRootLogin yes` without passwords, keyboard-interactive without UsePAM, or key-only root login under the `default` profile.
- `INFO`: `Match` blocks were evaluated and did not weaken outside login settings.

## Why it matters

`sshd -T` without `-C` ignores `Match` blocks. A `Match User`, `Match Group`, `Match Address`, or `Match LocalPort` block can silently re-enable password or root authentication even when global settings look hardened.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Inspect the matching blocks reported by `audit.sh` and test effective settings with:
   ```bash
   sudo sshd -T -C user=<account>,host=203.0.113.1,addr=203.0.113.1,laddr=<server-ip>,lport=<ssh-port> | grep -Ei '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|authenticationmethods) '
   ```
2. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
3. Remove password overrides from `Match` blocks or restrict `Match` blocks to private/VPN source addresses rather than public addresses.
4. Validate with `sudo sshd -t` and reload with `sudo systemctl reload ssh`.
5. Test login from a **new, unmultiplexed** session and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md).

## Exceptions

`Match` blocks scoped to an internal VPN subnet (such as WireGuard or Tailscale) or service-account blocks that keep `AuthenticationMethods publickey` (or `publickey,keyboard-interactive` / `publickey,password` 2FA) do not trigger `FAIL` for outside connections.
