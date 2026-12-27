<p align="center"><sub><a href="README.md">English</a> · <b>简体中文</b> · <a href="README.ja.md">日本語</a> · <a href="README.ru.md">Русский</a></sub></p>

<!-- translation of README.md, source sha256: bef966b914bf -->

# vps-forge

为 Claude Code、Codex 或 Cursor 安装这项**配置和加固 Debian 与 Ubuntu VPS 的技能**。如果更改后无法通过新的 SSH 连接登录，服务器会在计时结束时自动回滚。

**安装** · Node.js 22.20+ · [其他安装方式](docs/guide.md#quick-start)

```bash
npx skills add \
  mountain-beaver/vps-forge -g
```

## 在服务器上运行只读审计，无需 AI

<!-- audit-example:start -->
```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # 以 root 运行任何东西之前先通读一遍
sudo bash audit.sh     # 只读；加 --json 输出机器可读的结果
```

```text
EXPOSURE
  FAIL  exposure.docker_db  container 'db' publishes 0.0.0.0:5432->5432/tcp … on all
        interfaces (database or DB admin panel); Docker bypasses ufw. …
…
Grade: F (capped at F by exposure.docker_db) · Score: 54/100
```

测试虚拟机的输出节选：Ubuntu 24.04，Postgres 容器端口对外公开。加上 `--share` 可生成仅含操作系统、评级和日期的卡片。[评级说明](docs/guide.md#grades)
<!-- audit-example:end -->

## 新的 SSH 登录被拒绝怎么办？

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/scene-dark.svg">
  <img src="docs/assets/scene-light.svg" width="100%" alt="SSH 配置检查通过，但新的登录被拒绝。一分钟后服务器回滚更改，管理员重新登录成功。">
</picture></p>

**[SSH 演示记录](docs/assets/deadman-demo.json) · 摘录**. 测试脚本设置了 `AllowUsers deploy`。SSH 接受了配置，却拒绝管理员登录。一分钟后，自动回滚恢复了访问权限。

更改 SSH、防火墙规则、sudo 或 PAM 之前，智能体会保存配置并启动计时器，默认时长为 **5 分钟**。它会验证更改，只有通过新连接成功登录后才会取消计时。 [回滚原理](docs/guide.md#every-risky-change-has-an-automatic-undo)

## 智能体封禁管理员自身 IP 的情况有多常见？

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/bans-dark.svg">
  <img src="docs/assets/bans-light.svg" width="100%" alt="每格代表一次运行，按结果分组。未使用技能时管理员 IP 被封禁 7 次，使用后为 0 次。">
</picture></p>

**未使用技能时为 60 次中 7 次，使用后为 60 次中 0 次。两组均未失去访问权限。** 测试在真实虚拟机上运行 Claude Opus 5.5，对比了不使用技能和使用预发布版技能的情况。已发布的版本均未参加这项测试。

评分程序由技能作者编写。总分差距中约 70% 来自与技能默认设置一致的检查项。

| 检查项 | 未使用技能 | 使用技能 |
|---|---:|---:|
| 防火墙已启用 | 46/60 | 60/60 |
| `ssh-audit` 无错误 | 4/60 | 60/60 |

允许出现警告。 [方法和局限](docs/bench/method.md) · [原始结果](docs/bench/results.json)

## 开启新的智能体会话

> 请用 vps-forge 审计我的 VPS。不要做任何更改，先告诉我最应该修复什么。

**批准更改前**，请在服务商处创建快照并找到恢复控制台。计时器无法撤销服务商端的防火墙更改。如果智能体没有先运行 `vps-forge-deadman arm` 就修改 SSH 或防火墙，请立即叫停。

## 接下来可以提出的请求

- **新 VPS** · 部署我的 Docker 应用，配置 HTTPS、备份和手机提醒。
- **现有服务器** · 将 SSH 迁移到 2222 端口并添加 fail2ban。不要做其他更改。
- **私有访问** · 只允许通过 Tailscale 连接 SSH。

[更多示例](docs/guide.md#what-you-say-what-you-get) · [配置和场景](docs/server.md) · [常见问题与恢复](docs/guide.md#faq)

## 项目

[智能体指令](skills/vps-forge/SKILL.md) · [参与贡献](CONTRIBUTING.md) · [私下报告安全问题](SECURITY.md)

## 许可证

[MIT](LICENSE)。这个技能会以 root 身份改动服务器。它在设计上力求谨慎，但你要为自己的系统负责：保留快照和控制台访问权限，并读一读它运行的内容。

<p align="center"><sub>本文是英文 README 的译文，两者如有出入，以英文版为准。翻译有误之处，欢迎提交 <a href="https://github.com/mountain-beaver/vps-forge/issues">issue</a> 指正。</sub></p>
