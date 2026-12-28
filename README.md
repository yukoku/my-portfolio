# Team Works

[![CI](https://github.com/yukoku/my-portfolio/actions/workflows/ci.yml/badge.svg?branch=master)](https://github.com/yukoku/my-portfolio/actions/workflows/ci.yml)

チームの作業をチケットで管理する、Rails 製のプロジェクト管理ツールです。ポートフォリオとして開発しています。

カンバンボードや期限の管理といった基本の機能に加えて、意味が近いチケットの検索と、会議のメモからチケットの下書きを作る AI 機能があります。どちらのモデルも手元で動くので、利用料はかからず、チケットやメモの内容が外部の AI サービスに送られることもありません。

![カンバンボード](docs/images/board.png)

## 主な機能

### カンバンボード

ステータスごとの列にチケットが並び、カードをドラッグするとステータスが変わります。列になるステータスは、プロジェクトのオーナーが追加や並べ替えをできます。

### ダッシュボード

ログインすると、自分が担当するチケットのうち期限切れのものと 7 日以内に期限が来るもの、参加プロジェクトの進捗が表示されます。

![ダッシュボード](docs/images/dashboard.png)

### メモからチケットを作る（AI）

議事録やメモを貼り付けると、AI がこれから行う作業を取り出し、担当者、期日、種別、優先度を入れた下書きを作ります。内容を確認して、選んだものだけがチケットになります。

![メモから作ったチケットの下書き](docs/images/ticket-drafts.png)

### チケットを意味で探す

「アカウントに入れない」で探すと「ログインできないことがある」が見つかるように、言葉が一致しなくても意味が近いチケットを探せます。チケットのページには、同じプロジェクトの似ているチケットも表示されます。

![チケットを意味で探す](docs/images/search.png)

### そのほかの機能

- **チケット**: コメント、ファイルの添付（1 つ 512KB まで、10 個まで）、ステータス、種別、優先度、担当者での絞り込み
- **変更履歴**: 誰が、いつ、何を変えたかの記録
- **同時編集の防止**: 編集中に他の人が更新していたら、上書きせずに相手の変更を取り込んで確認画面を表示
- **メール通知**: 担当になったときと、担当または作成したチケットにコメントが付いたときに送信
- **招待**: サービスへの招待と、登録済みユーザーのプロジェクトへの招待
- **権限**: プロジェクトを見られるのは参加メンバーだけ、編集やメンバーの管理ができるのはオーナーだけ（管理者はすべて可能）

## 使用技術

| 分類 | 技術 |
|---|---|
| 言語・フレームワーク | Ruby 3.4、Ruby on Rails 8.1 |
| データベース | PostgreSQL 18、pgvector |
| 画面 | Bootstrap 3、jQuery、CoffeeScript、SortableJS |
| 認証・招待 | Devise、devise_invitable |
| 検索・一覧 | ransack、kaminari、gretel |
| 意味の検索 | informers（ONNX Runtime）、neighbor |
| AI の下書き | Ollama、Gemma 4 |
| テスト・CI | RSpec、Capybara、Selenium、RuboCop、GitHub Actions |
| 開発環境 | Docker Compose |

本番環境は Heroku と Amazon S3 を想定した設定です。現在、公開しているサイトはありません。

## 工夫した点

- **AI の結果をそのまま登録しない**: 下書きは必ず人が確認します。担当者や優先度はプロジェクトにある候補から選ばせ、存在しない値が入らないようにしています。
- **小さいモデルの弱点を補う**: 手元で動く小さいモデルは日付の計算を間違えやすいので、「来週の金曜」などに当たる日付の一覧を渡して選ばせています。
- **検索で見えてはいけないチケットを出さない**: 意味の検索は、その人が閲覧できるチケットに絞ってから近さを比べます。
- **気づかない上書きを防ぐ**: 楽観的ロックと変更履歴を組み合わせ、自分が変えていない項目には相手の変更を取り込み、同じ項目を変えていたときは両方の値を見せます。

## 手元で動かす

[Docker](https://docs.docker.com/get-started/get-docker/)（Docker Compose を含む）が必要です。

```bash
git clone https://github.com/yukoku/my-portfolio.git
cd my-portfolio
docker compose build
docker compose up -d db
docker compose run --rm web rails db:create db:schema:load db:seed
docker compose up
```

サンプルデータを入れるときに、意味の検索で使うモデル（約 120MB）をダウンロードします。

起動したら <http://localhost:3000> を開きます。ログイン画面の「テストユーザーとしてログインする」を押すと、すぐに試せます。管理者で試す場合は、次のアカウントを使います。

| ユーザー | メールアドレス | パスワード |
|---|---|---|
| 管理者 | `admin@example.com` | `adminadmin` |
| テストユーザー | `test_user@example.com` | `password` |

アプリが送るメールは実際には配信されず、<http://localhost:3000/letter_opener> で確認できます。

### AI の下書きを使う

最初に一度だけ、モデル（約 4GB）をダウンロードします。使用中はメモリを約 5GB 使います。

```bash
docker compose run --rm web rails llm:pull
```

ダウンロードが終わったら、プロジェクトのページの「メモからチケットを作る」から使えます。CPU だけで動かすと、下書きができるまで数十秒かかります。

## テスト

```bash
docker compose run --rm web bundle exec rspec
docker compose run --rm web bundle exec rubocop
```

RSpec は、GitHub に push するたびに GitHub Actions でも実行されます。

## ライセンス

[MIT License](LICENSE)
