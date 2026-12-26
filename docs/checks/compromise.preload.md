# compromise.preload

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

`audit.sh` checks whether `/etc/ld.so.preload` exists and is non-empty (`-s`). If it contains any entry, `audit.sh` reports `FAIL`, prints the sanitized contents, and instructs you to investigate.

## Why it matters

Libraries listed in `/etc/ld.so.preload` are injected into almost every dynamically linked process on the system before normal shared libraries. Because it is rarely populated on standard Debian/Ubuntu servers and can intercept syscalls or hide files and processes, any non-empty file requires investigation. It is a high-signal heuristic, not proof of compromise on its own.

## How to fix

1. Inspect `/etc/ld.so.preload`, check which package owns each listed `.so` path (`dpkg -S <path>`), and verify package integrity (`debsums -s` if installed).
2. If you do not recognize the library or it is not owned by a trusted package you installed, stop hardening, take a provider snapshot to preserve evidence, and follow [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md) rather than attempting to clean the host in place.
3. If it belongs to a known local library you no longer need (for example an old memory allocator or monitoring preload), remove the entry after verifying nothing depends on it.

See [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).

## Exceptions

Certain observability agents, custom allocators (such as `libjemalloc`), or specialized container/virtualization environments deliberately use `/etc/ld.so.preload`. Verify the library path, package ownership, and checksum before accepting it.
