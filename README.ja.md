![Sparekey: AI エージェントが Mac のロックを解除し、作業してから再びロックします](docs/assets/banner.png)

Sparekey は、AI エージェントがログイン済みの自分の Mac のロックを解除し、作業中は画面を隠し、タスクが終わったら再びロックできるようにする macOS CLI です。

[English](README.md) · [한국어](README.ko.md) · 日本語 · [简体中文](README.zh-CN.md) · [Español](README.es.md)

## 仕組み

1. エージェントが `sparekey unlock` を実行します。あなたのユーザーとして動く署名済み helper がロック画面を確認し、ログインキーチェーンに保存したパスワードを入力して、ディスプレイをカバーで覆います。
2. エージェントはカバーの下で作業します。エージェントのスクリーンショットにはデスクトップが写り、Mac の前にいる人にはカバーが見えます。
3. エージェントはロック解除時のトークンで `sparekey lock` を実行します。先に戻ってきたときは **Take Control** を選び、Touch ID かパスワードで確認してください。画面が戻り、エージェントは Mac を再ロックできなくなります。

![エージェントの作業中に表示される Sparekey のカバー](docs/assets/cover.png)

## 要件

- macOS 13 以降で、自分のアカウントにログイン済みであること。起動時の FileVault の解除、ログイン、他のアカウントのロック解除はできません。
- Swift 5.9 以降を含む Xcode Command Line Tools。Homebrew はソースからビルドします。
- ロック解除された Mac のローカルターミナル。setup は `sudo` を使わず通常ユーザーで実行します。

## インストール

```sh
brew install yoonpooh/tap/sparekey
sparekey setup
sparekey doctor
```

setup は helper のコピーに署名し、ログインパスワードをログインキーチェーンに保存し、ユーザーごとの LaunchAgent を起動して、インストールするエージェントスキルを尋ねます。質問を省くには `--skill codex`、`--skill claude`、`--skill claude,codex`、`--no-skill` のいずれかを付けます。
パスワードは setup の非表示プロンプトにだけ入力してください。macOS が署名鍵の使用を尋ねたら、**常に許可** ではなく **許可** を選びます。setup に案内されたら、システム設定 > プライバシーとセキュリティ > アクセシビリティで helper をオンにします。

`sparekey doctor` が `All checks passed.` で終われば、エージェントは Sparekey を使えます。スキルを読み込ませるため、新しいエージェントの会話を始めてください。

ソースからビルドする場合は、このリポジトリを clone して `swift build -c release` と `.build/release/sparekey setup` を実行します。helper は `~/Library/Application Support/sparekey/bin/sparekey` に入るので、名前だけで実行するには `PATH` 上のディレクトリにリンクしてください。

## 0.3.17 からのアップグレード

```sh
brew upgrade sparekey
sparekey setup
sparekey doctor
sparekey --version
```

setup を実行するまでは、バックグラウンドの helper がまだ 0.3.17 のため、コマンドは `helper_version_mismatch` で失敗します。setup は以前と同じ署名 ID で helper を置き換えます。最初に `--identity NAME` で設定した場合は、同じオプションをもう一度付けてください。
helper が保存済みパスワードを読めるなら、setup はパスワードを尋ねません。アクセシビリティがオフと表示されたら setup の案内に従ってください。
0.3.17 がインストールしたスキルは確認なしで更新されます。編集したスキルは先に確認し、`SKILL.md.bak` を残します。
doctor が `All checks passed.` で終わり、バージョンが `sparekey 2.0.0` ならアップグレードは完了です。その後、新しいエージェントの会話を始めてください。

## 使い方

インストールしたスキルが、いつロックを解除し、どう後片付けするかをエージェントに伝えます。ロックされた Mac で手動で実行するには次のとおりです。

```sh
sparekey probe --json
sparekey unlock --json
sparekey lock --lock-token "$TASK_LOCK_TOKEN" --json
```

`probe` は画面を起こし、パスワードに触れずにログイン欄を確認します。`unlock` が成功すると `lockToken` を返します。外部に漏らさず、タスクの終わりに `lock` へ渡してください。`probe` がすでにトークン付きで `state: "unlocked"` を返した場合は `unlock` を省きます。
`TASK_LOCK_TOKEN` はそのトークンのためのプレースホルダーで、設定ではありません。最初からロック解除されていた Mac は再ロックせず、後片付けに `--force` を使わず、`relock_revoked` のときは Mac をそのままにしてください。

すべてのコマンド、オプション、JSON フィールド、終了コードは [CLI リファレンス](docs/CLI.md) にあります。設定ファイルの代わりにオプションを使います。`unlock --no-cover` は一度だけカバーを省き、`setup --reset-password` は保存済みパスワードを置き換え、`sparekey skill install --agent codex` は後からスキルを追加します。

## 安全性

インストール前に [セキュリティポリシー](SECURITY.md) を読んでください。

- あなたのユーザーとして動くプロセスはどれでも helper にロック解除を頼めるため、信頼できる個人アカウントでだけ使ってください。helper はネットワークではなく、非公開のローカルソケットだけで待ち受けます。
- helper はパスワードを読む前にコンソールセッション、Apple 署名の `loginwindow`、アカウント名、セキュアなパスワード欄を確認し、1 回の試行で最大 1 回だけ送信します。30 秒の制限とサーキットブレーカーが試行の繰り返しを止めます。
- カバーは画面を隠しますがロックではありません。Mac の前にいる人は見えないまま入力できます。トークンは 60 分の画面保持が終わったとき、Mac がロックされたとき、helper が再起動したときにも失効します。
- ログインパスワードをチャット、コマンド引数、環境変数に入れず、ロックトークンをログに残さないでください。

## トラブルシューティング

まず `sparekey doctor` を実行します。doctor はインストールと権限を確認し、現在のロック画面を解除できるかは確認しません。

| コード | 対処 |
| --- | --- |
| `not_set_up`, `helper_not_running`, `helper_version_mismatch` | ローカルターミナルで `sparekey setup` を実行します。 |
| `accessibility_missing` | プライバシーとセキュリティ > アクセシビリティで helper をオンにします。すでにオンなら削除して追加し直し、setup を再実行します。 |
| `credential_unavailable` | ローカルで setup を再実行し、求められたらパスワードを入力します。 |
| `breaker_tripped`, `unlock_not_confirmed` | 試行を止めます。パスワードを変えた場合はローカルで `sparekey setup --reset-password` を実行します。 |
| `rate_limited` | 30 秒待ちます。ループで再試行しないでください。 |
| `login_account_mismatch`, `login_window_unsupported`, `field_not_ready` | 止まってエラーを読みます。確認できない欄には何も入力されません。 |
| `relock_revoked` | ユーザーが操作を引き継ぎました。Mac をそのままにします。 |
| `display_sleep_not_confirmed` | すでにロックされている可能性があります。ほかの操作の前に `sparekey status` を確認します。 |

エージェントが試せる限定的なダイアログ復旧は [エージェントスキル](skills/sparekey/SKILL.md) にあります。probe が失敗してもパスワードは送信されません。

## アンインストール

ローカルターミナルで `sparekey uninstall` を実行し、続けて `brew uninstall sparekey` を実行します。uninstall は helper、保存済みパスワード、LaunchAgent、ランタイムファイル、Sparekey がインストールしたスキルを削除します。署名 ID、アクセシビリティの項目、編集したスキルは残します。

## 開発

```sh
scripts/check.sh
python3 scripts/render-assets.py
```

`scripts/check.sh` は、インストール済みの helper やロック状態に触れずに CI のチェックをすべて実行します。鍵のマーク、カバー、バナーを変えたら `scripts/render-assets.py` を再実行してください。helper と同じコードで `docs/assets` の画像を描き直します。[shimmer レンダラー](scripts/render-shimmer/README.md) はカバーのアニメーションを画面外でサンプリングします。[署名スパイク](scripts/spike/README.md) はローカルのキーチェーンと LaunchAgent の状態を変えるため、意図したときだけ実行してください。

リリース履歴は [変更履歴](CHANGELOG.md) にあります。ロック画面の扱いは [Cindy](https://github.com/makecindy/cindy) を参考にしましたが、Sparekey は独立した実装です。

## ライセンス

[MIT](LICENSE)、copyright yoonpooh。
