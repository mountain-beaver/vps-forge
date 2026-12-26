<p align="center"><sub><a href="README.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <b>日本語</b> · <a href="README.ru.md">Русский</a></sub></p>

<!-- translation of README.md, source sha256: bef966b914bf -->

# vps-forge

Claude Code、Codex、Cursor で **Debian と Ubuntu の VPS を設定・強化するスキル**です。設定変更後に新しい SSH 接続でログインできなければ、タイマーで元の設定に戻ります。

**インストール** · Node.js 22.20+ · [その他の方法](docs/guide.md#quick-start)

```bash
npx skills add \
  mountain-beaver/vps-forge -g
```

## AI を使わずにサーバー上で読み取り専用の監査を実行

<!-- audit-example:start -->
```bash
curl -fsSLO https://raw.githubusercontent.com/mountain-beaver/vps-forge/v1.3.0/skills/vps-forge/scripts/audit.sh
less audit.sh          # root で何かを実行する前に中身を読む
sudo bash audit.sh     # 読み取り専用。--json で機械可読な出力
```

```text
EXPOSURE
  FAIL  exposure.docker_db  container 'db' publishes 0.0.0.0:5432->5432/tcp … on all
        interfaces (database or DB admin panel); Docker bypasses ufw. …
…
Grade: F (capped at F by exposure.docker_db) · Score: 54/100
```

テスト用 VM の出力の抜粋です（Ubuntu 24.04、Postgres コンテナを外部に公開）。`--share` を付けると、OS、評価、日付だけのカードを出力します。[評価の意味](docs/guide.md#grades)
<!-- audit-example:end -->

## 新しい SSH 接続でログインできなかったら？

<p><picture>
  <source media="(max-width: 700px) and (prefers-color-scheme: dark)" srcset="docs/assets/mobile-dark.svg">
  <source media="(max-width: 700px)" srcset="docs/assets/mobile-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/scene-dark.svg">
  <img src="docs/assets/scene-light.svg" width="100%" alt="SSH の設定チェックは通りますが、新しいログインは拒否されます。1 分後に設定が元に戻り、管理者が再びログインできます。">
</picture></p>

**[SSH デモの記録](docs/assets/deadman-demo.json) · 抜粋**. テストスクリプトが `AllowUsers deploy` を設定しました。SSH の設定は有効でしたが、管理者はログインできませんでした。1 分後に設定が戻り、再び接続できました。

SSH、ファイアウォール、sudo、PAM の設定を変更する前に、エージェントは設定を保存してタイマーを開始します。既定は **5 分**です。変更を検証し、新しい接続でログインできた場合にのみタイマーを解除します。 [ロールバックの仕組み](docs/guide.md#every-risky-change-has-an-automatic-undo)

## エージェントが管理者自身の IP をブロックした頻度は？

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/bans-dark.svg">
  <img src="docs/assets/bans-light.svg" width="100%" alt="各マスは結果別に並べた 1 回の試行です。管理者 IP のブロックはスキルなしで 7 回、ありで 0 回でした。">
</picture></p>

**スキルなしで 60 回中 7 回、ありで 60 回中 0 回。どちらのグループでもアクセスを失った例はありません。** 実際の仮想マシンで Claude Opus 5.5 を使い、リリース前のスキルの有無を比較しました。リリース済みのバージョンは未測定です。

採点プログラムはスキルの作者が作成しました。総合点の差の約 70% は、スキルの既定値に合致する検査項目によるものです。

| 検査項目 | スキルなし | スキルあり |
|---|---:|---:|
| ファイアウォール有効 | 46/60 | 60/60 |
| `ssh-audit` エラーなし | 4/60 | 60/60 |

警告は許容します。 [手法と限界](docs/bench/method.md) · [生データ](docs/bench/results.json)

## エージェントの新しいセッションを開始する

> vps-forge で VPS を監査してください。変更は加えず、最初に直すべき点を教えてください。

**変更を承認する前に**、プロバイダー側でスナップショットを取り、復旧用コンソールの場所を確認してください。プロバイダー側のファイアウォール設定はタイマーで戻せません。エージェントが `vps-forge-deadman arm` を実行せずに SSH やファイアウォールを変更しようとしたら、停止してください。

## 次に依頼すること

- **新しい VPS** · Docker アプリをデプロイして、HTTPS、バックアップ、スマホへの通知を設定してください。
- **既存サーバー** · SSH をポート 2222 に移し、fail2ban を追加してください。他は変更しないでください。
- **非公開アクセス** · SSH は Tailscale 経由のみ許可してください。

[その他の例](docs/guide.md#what-you-say-what-you-get) · [設定とプロファイル](docs/server.md) · [よくある質問と復旧方法](docs/guide.md#faq)

## プロジェクト

[エージェント向けの手順](skills/vps-forge/SKILL.md) · [開発への参加](CONTRIBUTING.md) · [セキュリティ問題を非公開で報告](SECURITY.md)

## ライセンス

[MIT](LICENSE)。このスキルは root としてサーバーに変更を加えます。慎重に動くよう作られていますが、システムの責任はあなたにあります。スナップショットとコンソールへのアクセスを確保し、スキルが実行する内容を読んでください。

<p align="center"><sub>これは英語版 README の翻訳です。内容が異なる場合は英語版が正しいものとします。誤りに気づいたら <a href="https://github.com/mountain-beaver/vps-forge/issues">issue</a> でお知らせください。</sub></p>
