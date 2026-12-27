<p align="center"><sub><a href="README.md">English</a> · <b>简体中文</b> · <a href="README.ja.md">日本語</a> · <a href="README.ru.md">Русский</a></sub></p>

<!-- translation of README.md, source sha256: ca2b7041dd87 -->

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

**vps-forge** 是一项免费技能，教 Claude Code、Codex、Cursor、Copilot 和 Gemini CLI 配置并加固 Debian 或 Ubuntu 服务器。如果更改 SSH 或防火墙后你无法登录，**服务器会在 5 分钟后自动撤销更改。**

**开始游戏** · Node.js 22.20+ · [其他安装方式](docs/guide.md#quick-start)

```bash
npx skills add mountain-beaver/vps-forge -g
```

然后告诉智能体你想要什么：

> 把这台服务器配置成生产环境，运行我的 Docker 应用，要有 HTTPS、备份和手机告警。

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/map-mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/map-mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-dark.svg">
  <img src="docs/assets/readme/map-light.svg" width="100%" alt="世界地图。SSH 密钥、防火墙、fail2ban、自动更新、Docker、HTTPS、备份和手机告警，一路通向生产服务器。">
</picture></p>

可以走完整条路线，也可以只去一站：“把 SSH 改到 2222 端口并添加 fail2ban，别的都不要动。” [更多示例](docs/guide.md#what-you-say-what-you-get)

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
