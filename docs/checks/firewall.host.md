# firewall.host

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

As root, `audit.sh` checks whether a host firewall is active with a default-deny incoming policy:

- `ufw`: active (`Status: active`) with `Default: deny (incoming)` or `reject (incoming)`.
- Otherwise `nftables` (`nft list ruleset`) or `iptables`: an `input` hook chain ending in `policy drop` or an unconditional final `drop`/`reject` rule (such as OCI's final `REJECT`).
- Without root, the check is `SKIP`ped.

## Why it matters

Without a host firewall defaulting to deny incoming traffic, any service that binds to `0.0.0.0` or `::` (including newly installed packages or misconfigured daemons) is reachable directly from the internet.

## How to fix

Always wrap firewall changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Inspect listening ports first (`ss -H -tulpn`) so you do not cut off an intended service.
2. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
3. Configure `ufw` with your admin IP exempted before the SSH rate limit:
   ```bash
   sudo ufw default deny incoming
   sudo ufw default allow outgoing
   sudo ufw default deny routed
   sudo ufw prepend allow from <admin-ip> to any port <ssh-port> proto tcp comment 'admin'
   sudo ufw limit <ssh-port>/tcp comment 'ssh'
   # plus any required public ports (e.g. 80,443/tcp for web)
   sudo ufw --force enable
   sudo ufw status verbose
   ```
4. Test from a **new, unmultiplexed** SSH connection and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/firewall.md](../../skills/vps-forge/references/firewall.md) and [references/providers.md](../../skills/vps-forge/references/providers.md).

## Exceptions

An external cloud/provider firewall (Hetzner, DigitalOcean, AWS Security Groups, etc.) is useful as a second layer, but `audit.sh` cannot inspect it from inside the server. Passing `--provider-firewall` records `INFO firewall.provider` ("declared, not verified") without raising the grade; keep a host firewall active as defense in depth.
