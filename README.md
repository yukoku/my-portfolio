# my-portfolio
This is my portfolio site. This app is project management tool.  

概要  
プロジェクト管理ツール

機能一覧
- ユーザー登録機能, 認証機能 (devise)
- ユーザー招待機能 (devise-invitable)
  - プロジェクト招待機能 (ActionMailer)
- プロジェクト作成機能
  - チケット作成機能
    - コメント機能
    - 種別・ステータス・優先度の選択 (選択肢はプロジェクトごとに編集可能)
- ページネーション機能 (kaminari)
- チケット検索・絞り込み機能 (ransack)
- 意味が近いチケットの検索・表示 (pgvector, neighbor, informers)
- AI によるチケットの下書き作成 (Ollama, Gemma 4)
  - 初回だけ `docker compose run --rm web rails llm:pull` でモデル (約 4GB) をダウンロードします。使用中はメモリを約 5GB 使います
- 画像投稿機能 (AWS-S3, ActiveStorage)
- パンくずリスト (gretel)
- I18nによる日本語化

使用している技術一覧
- Ruby on Rails
- rspec
- PostgreSQL (pgvector)
- heroku
- S3(AWS)
- bootstrap3
- docker

詳細はポートフォリオのaboutページに記載しています。
