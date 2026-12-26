# firewall.ipv6

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

When the server has a public IPv6 address (a global-scope address outside `fc00::/7`), `audit.sh` checks that the active host firewall also defaults to deny incoming IPv6 traffic:

- Under `ufw`: `IPV6=yes` in `/etc/default/ufw`.
- Under `nftables`/`iptables`: an `inet` or `ip6` input base chain ending in `drop`/`reject`, or `ip6tables` `INPUT` ending in `DROP`/`REJECT`.

If the server has no public IPv6 address (or only ULA `fc00::/7`), this check is not emitted.

## Why it matters

Filtering only IPv4 on a dual-stack server leaves every listening service wide open over IPv6, bypassing the IPv4 firewall completely.

## How to fix

Always wrap firewall changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
2. For `ufw`, set `IPV6=yes` in `/etc/default/ufw`, ensure your SSH rules cover IPv6 (`ufw status` shows `(v6)` entries), and reload:
   ```bash
   sudo sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw
   sudo ufw reload
   sudo ufw status verbose
   ```
   For native `nftables`, use a `table inet` input chain (or add matching `ip6` / `ip6tables` rules).
3. Test from a **new, unmultiplexed** SSH connection and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/firewall.md](../../skills/vps-forge/references/firewall.md).

## Exceptions

Hosts without a public global IPv6 address (IPv4-only or ULA-only) do not trigger this check.
