# This file should contain all the record creation needed to seed the database with its default values.
# The data can then be loaded with the rails db:seed command (or created alongside the database with db:setup).
#
# Examples:
#
#   movies = Movie.create([{ name: 'Star Wars' }, { name: 'Lord of the Rings' }])
#   Character.create(name: 'Luke', movie: movies.first)

Faker::Config.locale = :ja

admin_user = User.new(
  name: "admin",
  email: "admin@example.com",
  password: 'adminadmin',
  admin: true)
admin_user.skip_confirmation!
admin_user.save!
admin_user.confirm

test_user = User.new(
  name: "test_user",
  email: "test_user@example.com",
  password: "password")
test_user.skip_confirmation!
test_user.save!
test_user.confirm

50.times do |n|
  name = Faker::Name.unique.name
  email = "test#{n + 1}@example.com"
  password = 'password'
  user = User.new(name: name,
               email: email,
               password: password)
  user.skip_confirmation!
  user.save!
  user.confirm
end

all_users = User.all
owners = all_users.slice(0, 5)
members = all_users.slice(5, 45)

# create projects
owners.each do |owner|
  description = Faker::Lorem.paragraphs.inject { |result, paragraph| result + paragraph + "\n" }
  project_name = "#{owner.name}'s project"
  project = owner.projects.create!(name: project_name, description: description, due_on: 1.year.after)
  owner.project_members.last.update!(accepted_project_invitation: true, owner: true)
end

# add project members and create tickets
Project.all.each do |project|
  project_members = members.sample(8)
  project_members.each do |member|
    project.project_members.create!(user_id: member.id,
                                    accepted_project_invitation: true)
  end

  project_members << project.project_members.where(owner: true).first

  30.times do |i|
    ticket_attributes = {}
    ticket_attributes[:title] = Faker::Lorem.sentence
    ticket_attributes[:description] = Faker::Lorem.paragraphs.inject { |result, paragraph| result + paragraph +  "\n"}
    ticket_attributes[:due_on] = rand(100).day.after
    ticket_attributes[:assignee_id] = project_members.sample.id
    ticket_attributes[:creator_id] = project_members.sample.id
    project.ticket_metadata.each do |metadata|
      ticket_attributes[:"#{metadata.kind}_option"] = metadata.options.sample
    end
    ticket = project.tickets.create!(ticket_attributes)
  end
end

# 「意味で探す」と「似ているチケット」を試すためのプロジェクト（上の Faker の文章には意味がないため）
demo_project = Project.create!(name: "ネットショップ開発", description: "衣料品のネットショップを開発するプロジェクトです。", due_on: 6.months.after)
demo_project.project_members.create!(user: test_user, accepted_project_invitation: true, owner: true)
[
  ["ログインできないことがある", "正しいパスワードを入力しても、エラーが出て入れないという問い合わせが来ています。"],
  ["パスワード再設定のメールが届かない", "再発行を申し込んでも、案内のメールが迷惑メールにも入っていません。"],
  ["サインイン画面で認証エラーが出る", "スマートフォンの Safari で、メールアドレスを自動入力したときに起こります。"],
  ["商品一覧の表示が遅い", "商品が 1,000 件を超えるカテゴリで、ページが開くまで 8 秒かかります。"],
  ["トップページの読み込みに時間がかかる", "大きなバナー画像をそのまま配信しているのが原因のようです。"],
  ["領収書を PDF でダウンロードしたい", "経費の精算に使うため、購入履歴から発行できるようにします。"],
  ["請求書の宛名を変更できるようにする", "会社名と部署名を、注文した後でも直せるようにします。"],
  ["クレジットカード決済が失敗する", "一部のカードで、3D セキュアの確認の後に注文が完了しません。"],
  ["注文のキャンセル機能を追加する", "発送の前なら、購入者が自分で取り消せるようにします。"],
  ["商品の写真を拡大して見られるようにする", "生地の質感を確認したいという要望が多く寄せられています。"],
  ["在庫切れの商品に再入荷のお知らせを付ける", "登録した人に、入荷したときに通知を送ります。"],
  ["開発環境の構築手順を README に書く", "新しく参加した人が、1 日で動かせるようにします。"]
].each do |title, description|
  demo_project.tickets.create!(title: title, description: description, due_on: rand(1..60).days.after,
                               creator: test_user, assignee: test_user)
end

begin
  Ticket.embed_outdated
rescue TextEmbedder::Unavailable => e
  warn "意味の検索に使うベクトルを作れませんでした。後で rails tickets:embed を実行してください（#{e.message}）"
end
