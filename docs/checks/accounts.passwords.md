# accounts.passwords

- **Severity:** critical
- **Grade cap on FAIL:** F
- **Guardrail:** yes (PASS does not add points; FAIL adds full weight to the denominator)

## What is checked

As root, `audit.sh` inspects the password hash field (field 2) of `/etc/shadow`. Any account whose password hash field is empty (`""`) causes a `FAIL`. Locked (`!`, `*`) or hashed (`$...`) accounts pass. Without root privileges, this check is `SKIP`ped because `/etc/shadow` is not readable.

## Why it matters

An empty password field in `/etc/shadow` allows authentication without a password on local consoles, `su`, or any PAM service that accepts password login. This is a confirmed authentication weakness.

## How to fix

Lock the affected account password or set a strong password:

```bash
sudo passwd -l <user>
# or set a strong password if console login is needed:
sudo passwd <user>
```

Verify that no account has an empty field in `/etc/shadow`:

```bash
sudo awk -F: '$2==""{print $1}' /etc/shadow
```

See [references/ssh.md](../../skills/vps-forge/references/ssh.md) for account and password hygiene.

## Exceptions

There are no safe exceptions for an empty password hash on a Debian/Ubuntu server. Accounts that should not accept passwords must be locked (`!` or `*` in `/etc/shadow`), not left empty.
