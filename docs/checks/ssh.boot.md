# ssh.boot

- **Severity:** high
- **Grade cap on FAIL:** D
- **Guardrail:** no

## What is checked

When systemd is running and `sshd` is installed, `audit.sh` checks `systemctl is-enabled` for `ssh.service`, `ssh.socket`, `sshd.service`, and `sshd.socket`. If none of the present SSH units is enabled (or `enabled-runtime`, `static`, `alias`, `generated`), the check reports `FAIL`.

## Why it matters

A running SSH daemon that is not enabled at boot works only until the next reboot or kernel update. After reboot, SSH does not start and you lose remote access until you repair it through the provider console.

## How to fix

Always wrap SSH changes in the dead-man switch (`arm -> change -> validate -> test from a new session -> disarm`):

1. Arm the dead-man switch:
   ```bash
   sudo vps-forge-deadman arm 5
   ```
2. Enable the SSH unit appropriate for your release (`ssh.socket` on Ubuntu 24.04/26.04 socket-activated hosts, or `ssh.service` on Debian/classic hosts):
   ```bash
   sudo systemctl enable ssh
   # or on socket-activated hosts:
   sudo systemctl enable ssh.socket
   ```
3. Verify with `systemctl is-enabled ssh.service ssh.socket`, confirm `sudo sshd -t`, test a **new, unmultiplexed** SSH connection, and disarm:
   ```bash
   ssh -o ControlPath=none -o BatchMode=yes -p <port> <admin>@<host> 'sudo -n vps-forge-deadman disarm'
   ```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md) and [references/base.md](../../skills/vps-forge/references/base.md).

## Exceptions

None for a remotely administered server reached over SSH. On hosts reached exclusively through an out-of-band console or non-SSH management agent, OpenSSH can be removed rather than left disabled.
