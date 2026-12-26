# os.supported

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

`audit.sh` reads `ID` and `VERSION_ID` from `/etc/os-release` and compares them against current Debian and Ubuntu support windows:

- `PASS`: Debian 13, Ubuntu 24.04, Ubuntu 26.04, and Debian 12 / Ubuntu 22.04 while within standard security support.
- `WARN`: Debian 12 (in LTS since 2026-07-11), Ubuntu 22.04 after standard support ends (2027-06-01), or an untested distribution.
- `FAIL` (cap D): end-of-life Debian 10/11 or Ubuntu 18.04/20.04.

## Why it matters

Operating systems past standard support stop receiving timely security patches for core packages and libraries (or require paid extended security maintenance), leaving known vulnerabilities open even when unattended upgrades are enabled.

## How to fix

Plan a migration or rebuild onto a currently supported release (Debian 13 or Ubuntu 24.04/26.04). On production hosts, prefer provisioning a fresh server on a current release, verifying services, and cutting over rather than doing an in-place multi-release upgrade without a tested backup and snapshot.

See [references/distro-notes.md](../../skills/vps-forge/references/distro-notes.md) and [references/base.md](../../skills/vps-forge/references/base.md).

## Exceptions

Ubuntu 22.04 hosts attached to Ubuntu Pro (ESM) continue receiving security fixes during the ESM window, though `audit.sh` still warns after standard support ends to prompt an upgrade plan.
