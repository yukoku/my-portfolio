# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 概要

プロジェクト管理ツール（ポートフォリオ用 Rails アプリ）。Ruby 3.4.13 / Rails 8.1 / PostgreSQL 18 / Sprockets（bootstrap-sass 3, jquery-rails, CoffeeScript）。本番は Heroku（DB は `DATABASE_URL`）+ S3（ActiveStorage）。UI・I18n のデフォルトロケールは `:ja`。

## 開発環境とコマンド

開発・テストは Docker Compose 前提。`config/database.yml` は `host: db`、`spec/rails_helper.rb` の JS 系システムテストは `http://chrome:4444/wd/hub`（Selenium コンテナ）を前提にしているため、ホスト上で直接 `rspec` を実行しても DB/ブラウザに接続できない。

```bash
docker compose build
docker compose up                                   # http://localhost:3000
docker compose run --rm web rails db:create db:schema:load db:seed
docker compose run --rm web bundle exec rspec       # 全テスト
docker compose run --rm web bundle exec rspec spec/models/ticket_spec.rb:42   # 単一テスト
docker compose run --rm web bundle exec rubocop
```

- seed で `admin@example.com / adminadmin`（admin）と `test_user@example.com / password` が作成される。
- gem はイメージに入っている（ボリュームは使わない）。`Gemfile` / `Gemfile.lock` が変わったら `docker compose build` をやり直す。
- 開発環境のメールは letter_opener_web（`/letter_opener`）で確認する。
- CI（`.github/workflows/ci.yml`）は docker-compose と同じサービス名（`db`, `chrome`）でコンテナを立てて `bundle exec rspec` を実行する。DB は `db:schema:load` で作成するので、マイグレーション追加時は `db/schema.rb` もコミットすること。
- RuboCop は `.rubocop_todo.yml` を継承しており、`config/`・`db/migrate/` などは対象外。

## アーキテクチャ

### ドメインモデル
- `User`（Devise: confirmable, invitable）。`admin` フラグを持ち、admin は全プロジェクト・全チケットにアクセス可能。
- `Project` ↔ `User` は `ProjectMember` 経由の多対多。`ProjectMember` は `owner` フラグ、`accepted_project_invitation`、`project_invitation_token`（MD5 ハッシュ化して保存）を持つ。プロジェクト作成者は `owner: true, accepted_project_invitation: true` のメンバーとして登録される。
- `Ticket` は `creator` / `assignee`（どちらも `User`、optional）を持つ。`User` 削除時は `before_destroy` でチケットの `creator_id`/`assignee_id` を nil にする。
- チケットの「種別・ステータス・優先度」はカラムではなく EAV 構造：`TicketMetadata`（プロジェクトごとの項目定義。項目は名前ではなく `kind` = `attribute` / `status` / `priority` で区別する）、`TicketMetadataOption`（選択肢。`position` 順に並び、`closed` のステータスは「完了」扱い）、`TicketMetadataValue`（チケットごとに選んだ選択肢、`accepts_nested_attributes_for`）。デフォルトの項目と選択肢は `Project` の `after_create` で I18n 文字列から生成する。
  - 読み書きは `ticket.status_option` / `ticket.update(status_option: option)`（`priority_option`、`attribute_option` も同様）、完了の判定は `Ticket.closed` / `Ticket.not_closed` / `ticket.closed?` を使う。一覧では `Ticket.with_metadata` で N+1 を防ぐ。
  - ステータスは必須で、作成時に最初の未完了の選択肢が入る。他の項目は未設定があり得る。使用中の選択肢は削除できない。
- カンバンボード（`BoardsController#show`、`/projects/:project_id/board`）はステータスの選択肢ごとに列を作る。移動の保存は `TicketStatusesController#update`（JSON）。カードの並び（期日、ID 順）はサーバーと `board.js` の両方に書かれているので、変える場合はそろえる。ドラッグには `vendor/assets/javascripts/sortable.js`（SortableJS）を使う。
- 添付ファイルは `Ticket has_many_attached :attached_files`。モデル側で 1 ファイル 512KB 以下・最大 10 ファイルのバリデーション。未添付 blob の削除は `lib/tasks/scheduler.rake`（Heroku Scheduler 用）。

### 変更履歴と同時編集の防止
- `Ticket` は `TicketChangeTracking` を include し、更新のたびに変わった項目を `TicketHistory`（`details` は JSON）へ残す。項目名と値は ID ではなく変更時点の表示名で保存する。履歴に残す項目を増やす場合は `field_states` に追加する。
- 「誰が」は `Current.user`（`ApplicationController` で設定）から取る。
- `tickets.lock_version` による楽観的ロックを使う。種別などの値や添付ファイルだけの変更でも版が進むので、これらは必ず `ticket.update` / `ticket.save` を通して保存する（`TicketMetadataValue` を直接更新すると、履歴にも競合検知にも載らない）。
- 編集フォームの更新は `TicketUpdate`（`app/services`）を通す。フォームを開いた後に他の人が更新していたら保存せず、相手の変更を取り込んだフォームを 409 で表示する。

### 認可
認可ライブラリは使っておらず、各コントローラの `before_action` で個別にチェックしている（`ApplicationController` で全体に `authenticate_user!`）。
- 招待を承諾済みのプロジェクトメンバーまたは admin のみ（`Project#accessible_by?`）: tickets / comments / projects#show など
- オーナーまたは admin のみ（`Project#manageable_by?`）: projects の edit/update/destroy、project_members の new/create/destroy、チケットの選択肢の編集（`TicketMetadataOptionsController`）
- 一覧系は `User#accepted_projects` で絞り込む。`User#projects` / `Project#users` は未承諾の招待も含むので、認可には使わない。
- `projects/index` のビューにはオーナー判定が別に書かれているので、認可条件を変える場合はそちらも修正する。

### ダッシュボード
- ログイン後は `/dashboard` に移動する（ログイン前に開こうとしたページがあればそちらを優先。`ApplicationController#after_sign_in_path_for`）。
- 集計は PORO の `Dashboard`（`app/models/dashboard.rb`）にまとめている。期限切れ・期限間近は本人が担当の未完了チケット、進捗は参加プロジェクトの全チケットが対象。

### 招待フローは 2 種類ある
1. **サービスへのユーザー招待**: devise_invitable（`Users::InvitationsController`, `/users/invitation`）。
2. **既存ユーザーのプロジェクト招待**: 独自実装。`ProjectMembersController#create` が生トークンを生成し、ハッシュを `ProjectMember` に保存、`ProjectInvitationMailer` で `deliver_later` 送信。受諾は `edit/update` で、トークン一致・本人確認・未受諾を `before_action` で検証する。

### チケットの通知メール
`TicketMailer` を `TicketsController` / `CommentsController` から `deliver_later` で送信する。担当者の変更時は新しい担当者へ、コメント時は担当者と作成者へ送る。送信先は `Ticket#notifiable?` で絞り、操作した本人とチケットを閲覧できないユーザーには送らない。

### 意味の検索（pgvector）
- `TextEmbedder`（`app/services`）が文章を 384 次元のベクトルに変える。外部 API は使わず、informers（ONNX Runtime）でモデルをアプリの中で動かす。モデルは初回に Hugging Face から `tmp/models` へダウンロードする。
- チケットのタイトルか説明が変わると、`TicketEmbeddingJob` が `ticket_embeddings` を作り直す（`TicketEmbeddable`）。`tickets` の行は更新しないので、`lock_version` と変更履歴には影響しない。ベクトルがない・古いチケットは `rails tickets:embed` でまとめて作る。モデルを変えたときもこれを実行する。
- 検索は `TicketEmbedding.nearest_tickets` に集約し、`among` に閲覧できるチケットだけを渡す。`TicketSearch`（`/ticket_search`）は `User#accessible_tickets`、`Ticket#similar_tickets` は同じプロジェクトが対象。距離のしきい値はモデルごとに違うので、モデルを変えたら見直す。
- テストでは `FakeTextEmbedder`（`spec/support`）に差し替わり、モデルはダウンロードしない。
- DB のイメージは pgvector 入りの `pgvector/pgvector:pg18-trixie`（docker-compose と CI）。

### AI によるチケットの下書き
- `/projects/:project_id/ticket_drafts/new` にメモを貼ると、`TicketDraftJob` が下書きを作り、本人が確認して登録する。AI の結果を確認なしでチケットにしない。
- `LocalLlm`（`app/services`）が docker-compose の `ollama` サービスを呼ぶ。有料の API は使わない方針。モデルは `rails llm:pull` で一度だけダウンロードする。接続先は `OLLAMA_URL` で変えられる。
- `TicketDraftWriter` が指示文と JSON Schema を作る。担当者・種別・優先度はプロジェクトの候補から名前で選ばせて id に直す。小さいモデルは日付の計算を間違えやすいので、日付の一覧を渡している。モデルや指示文を変えたら、実際のモデルで結果を確かめる。
- 下書きは `TicketDraftBatch` に置き、登録か破棄をすると削除する。見られるのは作った本人だけ。
- テストでは `FakeLocalLlm`（`spec/support`）に差し替わり、モデルは使わない。

### その他の慣習
- PostgreSQL は `ORDER BY` がないと更新した行の順番が変わるため、一覧には必ず並び順を指定する。期限順は `order_by_due_on`（期限なしが先頭、同日は id 順）を使う。
- flash メッセージやページサイズは `config/initializers/constants.rb` の `Constants` モジュール（I18n キーのプレフィックス、`PER = 5`）を参照する。ユーザー向け文言は `config/locales/myapp.{ja,en}.yml` に追加する。
- 検索は ransack 4。検索対象を増やす場合は `Ticket.ransackable_attributes` / `ransackable_associations` / `ransackable_scopes` の許可リストに追加が必要。
- パンくずは gretel（`config/breadcrumbs.rb`）、ページネーションは kaminari。

## テスト
- RSpec のみ（`spec/models`, `spec/requests`, `spec/system`）。FactoryBot、shoulda-matchers、DatabaseRewinder（transactional fixtures は無効）。
- system spec はデフォルト `rack_test`、`js: true` のときのみリモート Selenium Chrome を使用。
- request spec では `spec/support/request_spec_helper.rb` の Warden ベースの `sign_in` を使う。