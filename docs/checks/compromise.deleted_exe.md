# compromise.deleted_exe

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

As root, `audit.sh` reads `/proc/[0-9]*/exe` symlinks for processes whose executable target ends with ` (deleted)`.

- If the deleted executable lived under `/tmp/`, `/var/tmp/`, or `/dev/shm/`, `audit.sh` reports `FAIL` and asks you to investigate.
- Deleted binaries from normal system paths (such as `/usr/bin/...`) report `INFO`, because package upgrades replace running binaries routinely.

## Why it matters

Dropping a binary into a world-writable temporary directory, executing it, and immediately unlinking the file is a common evasion heuristic. It warrants investigation, though by itself it is a heuristic rather than proof of compromise.

## How to fix

1. Identify the PID, owner, command line, parent process, and open network sockets:
   ```bash
   sudo ls -l /proc/[0-9]*/exe 2>/dev/null | grep '(deleted)'
   sudo ps -ef | grep <pid>
   sudo ss -tnp | grep "pid=<pid>,"
   ```
2. If the process is unrecognized, stop hardening, preserve evidence (provider snapshot), and follow the response checklist in [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).
3. If it belongs to a known installer or self-extracting tool, restart or move that service to a proper directory under `/usr/local/bin/` or `/opt/`.

See [references/audit-mode.md](../../skills/vps-forge/references/audit-mode.md).

## Exceptions

Some self-extracting installers or build runners briefly unpack and unlink binaries in `/tmp`. If the audit ran during such a job, verify the parent process and re-run `audit.sh` after the job finishes.
