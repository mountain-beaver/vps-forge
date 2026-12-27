<p align="center"><sub><a href="README.md">English</a> · <b>简体中文</b> · <a href="README.ja.md">日本語</a> · <a href="README.ru.md">Русский</a></sub></p>

<!-- translation of README.md, source sha256: e72387095b15 -->

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/title-dark.svg">
  <img src="docs/assets/readme/title-light.svg" width="100%" alt="vps-forge。让 AI 加固你的 VPS。被锁在外面？服务器会自动回滚。一只橘猫在服务器机架之间跃起，去抓一把钥匙。">
</picture></p>

<p align="center">
  <a href="https://github.com/mountain-beaver/vps-forge/releases/latest"><img alt="最新版本" src="https://img.shields.io/github/v/release/mountain-beaver/vps-forge?style=flat-square&amp;labelColor=111632&amp;color=ea5227&amp;label=version"></a>
  <a href="https://github.com/mountain-beaver/vps-forge/actions/workflows/ci.yml"><img alt="CI 状态" src="https://img.shields.io/github/actions/workflow/status/mountain-beaver/vps-forge/ci.yml?branch=main&amp;style=flat-square&amp;labelColor=111632&amp;label=CI"></a>
  <a href="LICENSE"><img alt="许可证：MIT" src="https://img.shields.io/badge/license-MIT-0b7879?style=flat-square&amp;labelColor=111632"></a>
  <img alt="Debian 12, 13" src="https://img.shields.io/badge/Debian-12%20%7C%2013-335384?style=flat-square&amp;labelColor=111632">
  <img alt="Ubuntu 22.04, 24.04, 26.04" src="https://img.shields.io/badge/Ubuntu-22.04%20%7C%2024.04%20%7C%2026.04-335384?style=flat-square&amp;labelColor=111632">
</p>

**你的 AI 智能体能登录你的服务器。vps-forge 教它登录之后该做什么。**

你租了一台 Debian 或 Ubuntu 服务器，让 Claude Code、Codex、Cursor、Copilot 或 Gemini CLI 来配置。有了这项免费技能，智能体会按一套经过测试的计划执行：关闭不该开放的入口，配置更新、HTTPS、备份和告警，并检查自己的工作。如果它对 SSH 或防火墙的更改让你无法登录，**服务器会在 5 分钟后自动撤销更改。**

**开始游戏** · Node.js 22.20+ · [其他安装方式](docs/guide.md#quick-start)

```bash
npx skills add mountain-beaver/vps-forge -g
```

然后告诉智能体你想要什么：

> 把这台服务器配置成生产环境，运行我的 Docker 应用，要有 HTTPS、备份和手机告警。

## 接下来会发生什么

1. 智能体最多问四个简短的问题：服务器的用途、需要多严格的防护、告警和备份发到哪里。
2. 它先检查服务器，不做任何更改，给出 A 到 F 的评级，并向你展示计划。
3. 它按计划逐步执行，每一步都说明改了什么、为什么改。
4. 最后它从外部测试结果，并给你一份报告：前后的评级、登录方式，以及还需要你完成的事项。

[观看一次真实运行](docs/guide.md#see-it-work)

## 它会配置什么

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/map-mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/map-mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-dark.svg">
  <img src="docs/assets/readme/map-light.svg" width="100%" alt="世界地图。SSH 密钥、防火墙、fail2ban、自动更新、Docker、HTTPS、备份和手机告警，一路通向生产服务器。">
</picture></p>

| 站点 | 完成后的服务器 |
|---|---|
| **SSH 密钥** | 你用自己的密钥以普通管理员用户登录。root 登录和密码登录都已关闭，猜密码也进不来。 |
| **防火墙** | 除需要的端口外全部关闭，IPv4 和 IPv6 一致。Docker 会绕过防火墙开放的端口也包括在内。 |
| **fail2ban** | 反复登录失败的地址会被封禁。你的地址会先加入忽略列表。 |
| **自动更新** | 安全更新自动安装。 |
| **Docker** | 容器位于 Web 服务器之后。数据库不对互联网开放。 |
| **HTTPS** | Caddy 或 nginx 为你的域名提供服务，证书自动续期。 |
| **备份** | 每天将加密副本发送到另一块磁盘或云存储。智能体会实际恢复一次，证明备份可用。 |
| **手机告警** | 通过 ntfy、Telegram 或 webhook 通知你 SSH 登录、服务故障、磁盘写满或备份失败。 |
| **生产服务器** | 服务器上的 `SERVER.md` 文件说明每个开放端口的用途以及如何恢复数据。 |

**适用于** Debian 12 和 13、Ubuntu 22.04、24.04 和 26.04，新服务器和正在运行的服务器均可。**不适用于** Fedora 或 RHEL、Kubernetes 节点、Proxmox，以及没有 root 权限的主机。

## 可以全做，也可以只做一件事

| 你说 | 智能体会做 |
|---|---|
| “检查我的服务器，什么都不要改。” | 给出一份把最严重问题排在前面的报告和一份计划。 |
| “把 SSH 改到 2222 端口并添加 fail2ban，别的都不要动。” | 只做这两件事，并用一行说明它还发现了什么。 |
| “只允许通过 Tailscale 使用 SSH。” | 确认能通过 Tailscale 登录之后，才关闭公网 SSH。 |
| “我的服务器被入侵了吗？” | 查找入侵迹象。如果发现，就停下来并帮助你重建服务器。 |
| “为 Coolify 准备好这台 VPS。” | 同样的防护，但保留 Coolify 所需的访问权限和端口。 |

[更多示例](docs/guide.md#what-you-say-what-you-get)

## 被锁在外面？服务器会自己继续

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/continue-mobile.svg">
  <img src="docs/assets/readme/continue.svg" width="100%" alt="登录被拒绝，猫掉了下去。计时器从 05:00 开始倒数，服务器恢复已保存的设置，猫回到检查点，以 admin 身份登录成功。">
</picture></p>

在对 SSH 或防火墙做有风险的更改之前，智能体会保存设置，并**在服务器上**启动计时器。如果新的登录成功，智能体就停止计时。如果失败，服务器会自行恢复原来的设置。

[回滚原理](docs/guide.md#every-risky-change-has-an-automatic-undo) · [一次锁定与恢复的记录](docs/assets/deadman-demo.json)

## 同一个 AI，有无技能的对比

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/scores-mobile.svg">
  <img src="docs/assets/readme/scores.svg" width="100%" alt="排行榜，各 60 次运行。防火墙已启用：未使用技能 46 次，使用后 60 次。SSH 扫描无失败项：4 次和 60 次。管理员自身 IP 被封禁：7 次和 0 次。">
</picture></p>

<sub>在真实虚拟机上运行 Claude Opus 5.5，使用的是预发布版技能。检查项由技能作者编写，总分差距中约 70% 来自与技能默认设置一致的检查项。 <a href="docs/bench/method.md">测试方法与局限</a></sub>

## 你的服务器能得几分？

无需 AI，即可得到从 A 到 F 的评级。脚本只读取信息，不做任何更改。

```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # 先通读一遍
sudo bash audit.sh
```

[评级说明](docs/guide.md#grades)

## 开始之前

> [!IMPORTANT]
> 该技能以 root 身份运行。请先在服务商处创建快照，并找到恢复控制台。计时器无法撤销服务商自带防火墙中的更改。

[指南](docs/guide.md) · [设置](docs/server.md) · [智能体读取的内容](skills/vps-forge/SKILL.md) · [参与贡献](CONTRIBUTING.md) · [安全](SECURITY.md) · [MIT](LICENSE)

<p align="center"><sub>本文是英文 README 的译文，两者如有出入，以英文版为准。翻译有误之处，欢迎提交 <a href="https://github.com/mountain-beaver/vps-forge/issues">issue</a> 指正。</sub></p>
