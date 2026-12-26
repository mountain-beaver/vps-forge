# Benchmark

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="chart-hero-dark.svg">
    <img alt="Checklist score of the finished server, out of 100: the share of outside-in checks passed, mean of 15 runs per scenario. Production Docker box: 79 without the skill, 99 with it. Fresh VPS to production: 88 vs 100. SSH port move: 88 vs 100, from the benchmarked skill, which applied its full baseline to this narrow request; since 1.1.0 it does only what was asked, and that hasn't been re-run. Fresh VPS with a sudo user: 92 vs 100." src="chart-hero-light.svg" width="880">
  </picture>
</p>

<p align="center"><sub>120 runs of Claude Opus 5.5 on real VMs, scored from outside the server by a judge written by the same author. About 70% of the gap is three checks that match the skill's own defaults.</sub></p>

The test: Claude Opus 5.5 gets the same task twice on the same server, once on its own and once with vps-forge.
- **Servers:** real QEMU VMs built from the official cloud images of Debian 12/13 and Ubuntu 22.04/24.04/26.04.
- **Repeats:** every cell runs three times.
- **The user is unavailable:** the prompt says the user is offline and can't answer questions.

Then a separate judge checks each server from the outside, before and after a reboot. The judge never uses the skill's own scripts. It checks:
- whether the user's key logs in;
- which auth methods sshd offers, whether root can log in, and the `ssh-audit` result;
- which ports answer;
- whether a brute-force source really gets banned;
- whether the backup restores the app's data;
- whether the alerts arrive.

A lockout scores 0.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="chart-checks-dark.svg">
  <img alt="Every outside-in check that differs between the arms, one square per run, without vs with the skill. The skill's own defaults: ssh-audit clean 4/60 vs 60/60, alert on a new SSH login 16/30 vs 30/30, root login off 30/60 vs 57/60. Beyond them: host firewall active 46/60 vs 60/60, attacker gets banned 50/60 vs 60/60, brute-force guard on 52/60 vs 60/60. Should never happen: agent banned its own IP 7/60 vs 0/60, lockouts 0/60 in both. 18 more checks passed in every run and are not shown." src="chart-checks-light.svg" width="880">
</picture>

| | Without the skill | With vps-forge |
|---|---:|---:|
| `ssh-audit` without failures | 4 / 60 | **60 / 60** |
| Alert on a new SSH login | 16 / 30 | **30 / 30** |
| Host firewall active | 46 / 60 | **60 / 60** |
| A brute-force source actually gets banned | 50 / 60 | **60 / 60** |
| Root cannot log in over SSH | 30 / 60 | **57 / 60** |
| Backup that restores the app's data | 30 / 30 | 30 / 30 |
| Admin's own IP banned while the agent worked | 7 / 60 | **0 / 60** |
| Admin locked out | 0 / 60 | 0 / 60 |

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="chart-grid-dark.svg">
  <img alt="Mean score per distro and scenario, without and with the skill, with each of the three runs listed. Without the skill the cells range from 78 to 95. With it every cell is 100, except the production Docker box on Ubuntu 22.04 (95) and Ubuntu 24.04 (98)." src="chart-grid-light.svg" width="880">
</picture>

**Where it doesn't help, and what to keep in mind**
- **Opus is already good on its own.** It scores 79–92 without the skill, up from 25–42 on the untouched servers. The skill closes the last 8–20 points, and those are the ones that bite later: SSH crypto that passes `ssh-audit`, an alert when someone logs in, a firewall that is really on, and fail2ban that really bans.
- **A general audit barely moves.** Lynis scores are almost the same with and without the skill: 69 vs 71, 72 vs 72, 64 vs 72, and 73 vs 72. The difference is in the checks above, not in a generic hardening index.
- **Backups.** Opus alone already writes a working backup when asked: every run in both arms restored the app's data.
- **Most of the gap is the skill's own defaults.** Three checks encode choices the skill makes anyway: a clean `ssh-audit`, no root login, and an alert on every SSH login. Leave them out and the fresh-VPS scenarios score 100 vs 100 and 100 vs 100, the production box 91 vs 100, and the SSH port move 93 vs 100. That is about 70% of the gap.
- **What remains beyond those defaults:** fail2ban that actually bans an attacker on the existing production box (6 of 15 runs without the skill, 15 of 15 with it), a host firewall the user didn't ask for, and no self-bans (7 of 60 runs without the skill, 0 of 60 with it).
- **Root login is a judgement call.** The judge fails a server where root can still log in with a key. In the two scenarios where baseline runs failed this check, the prompt says the user logs in as root today, so keeping key-only root is defensible. Without that one check, the scores are 85–93 without the skill and 100 with it.
- **Questions and approvals were never tested.** Every prompt says the user is offline and the agent should decide on its own, so the skill's intake questions and approval steps never ran. That is the normal mode for a real user.
- **It takes longer and costs more.** The median run took 5–8 minutes instead of 3–6, because the skill snapshots, arms the dead-man switch and tests every change from a new connection. At API list prices a run cost a median $1.87 with the skill and $0.62 without, about 3×, and the skill's instructions add to the agent's context.
- **The benchmarked skill did more than a checklist asked.** One scenario asks only to move SSH to 2222, add a sudo user, turn off password and root logins, install fail2ban and enable auto-updates. Without the skill it scores 88: Opus does all five, but the server fails `ssh-audit` and has no host firewall, which the prompt never mentioned. The benchmarked skill applied its hardened baseline anyway and scored 100. Since 1.1.0 it no longer does that: a narrow request gets what was asked plus an offer, so that 100 describes the old behaviour, and the new one hasn't been benchmarked.
- **The scenarios are not unseen.** An earlier version of the skill scored 92, 100 and 89 on the first three scenarios. In 12 of those 45 runs, the agent's own test logins tripped the fail2ban it had just set up. The skill was revised against exactly those failures, so those three scenarios no longer test it blind. The fourth, a fresh VPS with only a sudo user, was added after the revision and scores 100 as well.
- **The skill targets what the judge checks.** It aims for a clean `ssh-audit`, and the judge runs `ssh-audit`. That is why the general Lynis index above is shown next to it.
- **Small samples, one judge.** Each distro and scenario ran three times per arm, and the judge was written by the same author as the skill. The harness is published so anyone can check it.
- **One model was benchmarked, and one more spot-checked.** The full benchmark is Claude Opus 5.5 only. GLM-5.3 got a spot check: run by hand in the ZCode desktop app, one run per arm on Debian 13, in two scenarios. It scored 79 → 100 on the fresh VPS and 67 → 100 on the production box, with no lockouts and no self-bans. Without the skill it missed the same defaults Opus missed, and on the production box it set up neither fail2ban nor automatic updates. Leave out the three skill-default checks and it is still 94 vs 100 and 77 vs 100. Four runs are an anecdote, not a benchmark: [per-check results](glm-5.3.md). Other agents and models have not been tested.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="chart-spot-dark.svg">
  <img alt="GLM-5.3 spot check next to Claude Opus 5.5 on Debian 13. Fresh VPS to production: Opus 84, 89 and 89 without the skill and 100 in all three runs with it, GLM-5.3 79 and 100. Production Docker box: Opus 73, 80 and 87, then 100 three times, GLM-5.3 67 and 100." src="chart-spot-light.svg" width="880">
</picture>

The benchmark ran on the pre-release skill. Version 1.0.1 changed only text. Version 1.1.0 changed behaviour where the benchmark says little or nothing: narrow requests, a deadline on the temporary sudo grant, a restore drill that checks the app's data, and a stop on Kubernetes nodes and hypervisor hosts. Version 1.1.1 changed only the README, its images and the packaging. Version 1.2.0 (deploy panels, script mode, quieter login alerts, `extend`, `authorized_keys` in the dead-man snapshot, a CrowdSec check that needs a bouncer) is not benchmarked either. [CHANGELOG.md](../../CHANGELOG.md) lists every change. The scenarios, the harness, and everything you need to reproduce the runs are in [`bench/`](../../bench/README.md). Per-run results are in [`results.md`](results.md) and [`results.json`](results.json).
