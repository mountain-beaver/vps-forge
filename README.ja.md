<p align="center"><sub><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <b>日本語</b> · <a href="README.ru.md">Русский</a></sub></p>

<!-- translation of README.md, source sha256: e72387095b15 -->

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/title-dark.svg">
  <img src="docs/assets/readme/title-light.svg" width="100%" alt="vps-forge。AI が VPS を安全に設定。締め出されても、サーバーが元に戻します。オレンジ色の猫が鍵をつかもうとサーバーラックの間を跳んでいます。">
</picture></p>

<p align="center">
  <a href="https://github.com/mountain-beaver/vps-forge/releases/latest"><img alt="最新バージョン" src="https://img.shields.io/github/v/release/mountain-beaver/vps-forge?style=flat-square&amp;labelColor=111632&amp;color=ea5227&amp;label=version"></a>
  <a href="https://github.com/mountain-beaver/vps-forge/actions/workflows/ci.yml"><img alt="CI の状態" src="https://img.shields.io/github/actions/workflow/status/mountain-beaver/vps-forge/ci.yml?branch=main&amp;style=flat-square&amp;labelColor=111632&amp;label=CI"></a>
  <a href="LICENSE"><img alt="ライセンス：MIT" src="https://img.shields.io/badge/license-MIT-0b7879?style=flat-square&amp;labelColor=111632"></a>
  <img alt="Debian 12, 13" src="https://img.shields.io/badge/Debian-12%20%7C%2013-335384?style=flat-square&amp;labelColor=111632">
  <img alt="Ubuntu 22.04, 24.04, 26.04" src="https://img.shields.io/badge/Ubuntu-22.04%20%7C%2024.04%20%7C%2026.04-335384?style=flat-square&amp;labelColor=111632">
</p>

**AI エージェントはサーバーにログインできます。vps-forge は、そこで何をすべきかを教えます。**

Debian か Ubuntu のサーバーを借りて、Claude Code、Codex、Cursor、Copilot、Gemini CLI に設定を頼むとします。この無料スキルがあれば、エージェントはテスト済みの手順に従います。不要な入口を閉じ、更新、HTTPS、バックアップ、通知を設定し、自分の作業を確認します。SSH やファイアウォールの変更でログインできなくなっても、**5 分後にサーバーが変更を取り消します。**

**ゲームスタート** · Node.js 22.20+ · [その他のインストール方法](docs/guide.md#quick-start)

```bash
npx skills add mountain-beaver/vps-forge -g
```

あとは、してほしいことをエージェントに伝えます。

> このサーバーを Docker アプリの本番環境にして。HTTPS、バックアップ、スマホへの通知も付けて。

## この後の流れ

1. エージェントが最大 4 つの短い質問をします。サーバーの用途、保護の厳しさ、通知とバックアップの送り先です。
2. 何も変更せずにサーバーを調べ、A から F の評価を付けて、計画を見せます。
3. 計画を順に進め、何をなぜ変えるのかをその都度伝えます。
4. 最後に外部から結果をテストし、レポートを渡します。前後の評価、ログイン方法、あなたに残された作業がわかります。

[実際の実行を見る](docs/guide.md#see-it-work)

## 設定する内容

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/readme/map-mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/readme/map-mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-dark.svg">
  <img src="docs/assets/readme/map-light.svg" width="100%" alt="ワールドマップ。SSH 鍵、ファイアウォール、fail2ban、自動更新、Docker、HTTPS、バックアップ、スマホ通知を経て本番サーバーへ。">
</picture></p>

| ステージ | 設定後のサーバー |
|---|---|
| **SSH 鍵** | 自分の鍵を使い、一般の管理者ユーザーとしてログインします。root とパスワードでのログインは無効なので、パスワードを推測しても入れません。 |
| **ファイアウォール** | 必要なポート以外は IPv4 も IPv6 もすべて閉じます。Docker がファイアウォールを迂回して開くポートも対象です。 |
| **fail2ban** | ログインに何度も失敗するアドレスをブロックします。あなたのアドレスは先に除外リストに入ります。 |
| **自動更新** | セキュリティ更新は自動で入ります。 |
| **Docker** | コンテナは Web サーバーの背後に置かれます。データベースはインターネットに公開されません。 |
| **HTTPS** | Caddy か nginx があなたのドメインを配信し、証明書は自動で更新されます。 |
| **バックアップ** | 暗号化したコピーを毎日、別のディスクかクラウドストレージに送ります。エージェントが一度復元して、使えることを確かめます。 |
| **スマホ通知** | SSH ログイン、サービスの停止、ディスクの満杯、バックアップの失敗を ntfy、Telegram、webhook で知らせます。 |
| **本番サーバー** | サーバー上の `SERVER.md` に、開いているすべてのポートの理由と復元方法が書かれています。 |

**対応環境：** Debian 12 と 13、Ubuntu 22.04、24.04、26.04。新しいサーバーにも稼働中のサーバーにも使えます。**対象外：** Fedora や RHEL、Kubernetes ノード、Proxmox、root 権限のないホスティング。

## 全部でも、1 つだけでも

| あなたの依頼 | エージェントの作業 |
|---|---|
| 「サーバーを点検して。何も変更しないで。」 | 深刻な問題から順に並べたレポートと計画を出します。 |
| 「SSH をポート 2222 に移して fail2ban を追加して。それ以外は何もしないで。」 | その 2 つだけを行い、ほかに気づいた点を 1 行で伝えます。 |
| 「SSH は Tailscale 経由だけにして。」 | Tailscale 経由のログインを確認してから、公開 SSH を閉じます。 |
| 「サーバーは侵入されている？」 | 侵入の痕跡を探します。見つかれば作業を止め、再構築を手伝います。 |
| 「この VPS を Coolify 用に準備して。」 | 同じ保護をしつつ、Coolify に必要なアクセスとポートは開けておきます。 |

[その他の例](docs/guide.md#what-you-say-what-you-get)

## 締め出されても、サーバーが自力で続けます

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/continue-mobile.svg">
  <img src="docs/assets/readme/continue.svg" width="100%" alt="ログインが拒否され、猫が落ちます。タイマーが 05:00 からカウントダウンし、サーバーが保存した設定を復元すると、猫はチェックポイントに戻り admin としてログインできます。">
</picture></p>

SSH やファイアウォールの危険な変更の前に、エージェントは設定を保存し、**サーバー上で**タイマーを開始します。新しい接続でログインできれば、エージェントがタイマーを止めます。できなければ、サーバーが自動で元の設定に戻します。

[ロールバックの仕組み](docs/guide.md#every-risky-change-has-an-automatic-undo) · [締め出しと復旧の記録](docs/assets/deadman-demo.json)

## 同じ AI で、スキルの有無を比較

<p><picture>
  <source media="(max-width: 700px)" srcset="docs/assets/readme/scores-mobile.svg">
  <img src="docs/assets/readme/scores.svg" width="100%" alt="ハイスコア、各 60 回。ファイアウォール有効：スキルなし 46 回、あり 60 回。SSH スキャンで不合格なし：4 回と 60 回。管理者自身の IP をブロック：7 回と 0 回。">
</picture></p>

<sub>実際の仮想マシンで Claude Opus 5.5 とリリース前のスキルを使用。検査項目はスキルの作者が作成し、総合点の差の約 70% はスキルの既定値に合致する項目によるものです。 <a href="docs/bench/method.md">測定方法と限界</a></sub>

## あなたのサーバーは何点？

AI を使わずに A から F の評価がわかります。スクリプトは読み取るだけで、何も変更しません。

```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # まず中身を読む
sudo bash audit.sh
```

[評価の意味](docs/guide.md#grades)

## 始める前に

> [!IMPORTANT]
> スキルは root で動作します。先にプロバイダーでスナップショットを取り、復旧用コンソールの場所を確認してください。プロバイダー側のファイアウォールの変更は、タイマーでは元に戻せません。

[ガイド](docs/guide.md) · [設定](docs/server.md) · [エージェントが読む内容](skills/vps-forge/SKILL.md) · [貢献する](CONTRIBUTING.md) · [セキュリティ](SECURITY.md) · [MIT](LICENSE)

<p align="center"><sub>これは英語版 README の翻訳です。内容が異なる場合は英語版が正しいものとします。誤りに気づいたら <a href="https://github.com/mountain-beaver/vps-forge/issues">issue</a> でお知らせください。</sub></p>
