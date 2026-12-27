# exposure.docker

- **Severity:** high
- **Grade cap on FAIL:** C
- **Guardrail:** no

## What is checked

When Docker is running, `audit.sh` inspects every container's published port mappings (`docker ps`) and network mode (`docker inspect`):

- Loopback mappings (`127.0.0.1`, `::1`) pass silently.
- Web entry points (`80/tcp`, `443/tcp`, `443/udp`) are reported as `INFO` (unless they map to a database port or DB admin panel, which triggers `exposure.docker_db`).
- Under `--profile=paas` (or auto-detected Coolify, Dokploy, CapRover, Kamal, Dokku), known panel/swarm ports (`8000/tcp`, `6001/tcp`, `6002/tcp`, `3000/tcp`, `2377/tcp`, `7946/tcp`, `7946/udp`, `4789/udp`) are reported as `INFO`.
- Private-IP mappings and `network_mode: host` containers report `WARN`.
- Other public mappings (`0.0.0.0`, `::`, or a public IP) report `FAIL` (cap C) unless `DOCKER-USER` has explicit `DROP`/`REJECT` rules for that address family (under Docker's iptables backend), in which case `audit.sh` reports `WARN` stating that filtering of these ports is not verified. (Non-drop rules in `DOCKER-USER`, or Docker's nftables backend without `DOCKER-USER`, do not downgrade `FAIL`.)

## Why it matters

Docker publishes container ports through NAT/forwarding rules evaluated before `ufw`'s `INPUT` chain. A container published on `0.0.0.0:8080->8080/tcp` is reachable from the entire internet even when `ufw` denies incoming traffic by default.

## How to fix

1. **Preferred:** Bind internal services to loopback (`127.0.0.1:<port>:<port>`) and expose HTTP services through a reverse proxy (Caddy/nginx/Traefik) on `80/443`.
2. If a container port must be published directly (for example a game server or custom protocol), filter it in `DOCKER-USER` (such as pinned `ufw-docker`, applied inside a `vps-forge-deadman` window) or in an external provider firewall, or use your own `nftables` `hook forward` table if Docker runs with `"firewall-backend": "nftables"`.
3. Recreate updated containers (`docker compose up -d`) and verify with `docker ps`.

See [references/docker.md](../../skills/vps-forge/references/docker.md), [references/firewall.md](../../skills/vps-forge/references/firewall.md), and [references/paas.md](../../skills/vps-forge/references/paas.md).

## Exceptions

Services that intentionally accept direct internet traffic on non-80/443 ports (such as game servers on UDP or VPN endpoints) should be explicitly documented in `SERVER.md` and restricted to only the required port and protocol.
