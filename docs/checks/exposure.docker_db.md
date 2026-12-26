# exposure.docker_db

- **Severity:** critical
- **Grade cap on FAIL:** F
- **Guardrail:** yes (PASS does not add points; WARN/FAIL adds full weight to the denominator)

## What is checked

When Docker is running, `audit.sh` inspects every published port mapping (`HostIp:HostPort->ContainerPort/proto`) from `docker ps`, along with container names and images. It checks both the host port and the container port with protocol awareness (so mappings such as `0.0.0.0:443->5432/tcp` are caught as databases, not web proxies), plus known database admin panels (such as Adminer, phpMyAdmin, pgAdmin, Mongo Express, Redis Commander, RedisInsight, CloudBeaver, and pgweb).

Mappings bound to `127.0.0.1` or `::1` are ignored. Mappings published on `0.0.0.0`, `::`, or a public IP report `FAIL` unless `DOCKER-USER` contains explicit `DROP`/`REJECT` rules for that address family (under Docker's default iptables backend), in which case `audit.sh` reports `WARN` because it cannot verify that those rules actually restrict these ports.

## Why it matters

Docker inserts NAT/forwarding rules before `ufw`'s `INPUT` chain. Publishing a database, cache, search engine, or database admin UI on `0.0.0.0` or a public IP exposes it directly to the internet even when `ufw` defaults to deny.

## How to fix

1. **Preferred:** Remove `ports:` from the database service in `compose.yaml` so other containers reach it over the internal Docker network by service name.
2. If host tools or an SSH tunnel need access, bind explicitly to loopback:
   ```yaml
   ports:
     - "127.0.0.1:5432:5432"
   ```
   Then connect from your workstation through an SSH tunnel (`ssh -L 5432:127.0.0.1:5432 <admin>@<host>`) or over WireGuard/Tailscale.
3. For database admin panels, bind to `127.0.0.1` and access over an SSH tunnel or behind an authenticated reverse proxy.
4. Recreate the container (`docker compose up -d`) and verify with `docker ps`.

See [references/docker.md](../../skills/vps-forge/references/docker.md), [references/firewall.md](../../skills/vps-forge/references/firewall.md), and [references/databases.md](../../skills/vps-forge/references/databases.md).

## Exceptions

An intentional, TLS-only, IP-allowlisted remote database replica requires verified filtering outside `ufw` `INPUT` (for example in the provider firewall or verified `DOCKER-USER` / nftables forward rules) and strong authentication. Even with `DOCKER-USER` `DROP`/`REJECT` rules present, `audit.sh` keeps this check as `WARN` because it does not verify per-port rule semantics.
