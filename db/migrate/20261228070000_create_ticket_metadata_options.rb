# 種別・ステータス・優先度を自由入力から選択式に変える。
# 入力済みの値は、同じ名前の選択肢を作って引き継ぐ。
class CreateTicketMetadataOptions < ActiveRecord::Migration[7.0]
  # アプリ側のモデルや翻訳の変更に影響されないよう、マイグレーション専用の定義を使う
  class MigrationProject < ActiveRecord::Base
    self.table_name = "projects"
  end

  class MigrationTicket < ActiveRecord::Base
    self.table_name = "tickets"
  end

  class MigrationMetadata < ActiveRecord::Base
    self.table_name = "ticket_metadata"
  end

  class MigrationOption < ActiveRecord::Base
    self.table_name = "ticket_metadata_options"
  end

  class MigrationValue < ActiveRecord::Base
    self.table_name = "ticket_metadata_values"
  end

  DEFAULTS = {
    "attribute" => { name: "属性", options: %w[バグ 機能 サポート 環境構築 ドキュメント] },
    "status" => { name: "ステータス", options: %w[未着手 着手中 完了] },
    "priority" => { name: "優先度", options: %w[とても高い 高い 普通 低い とても低い] }
  }.freeze
  CLOSED_OPTION = "完了".freeze

  def up
    add_column :ticket_metadata, :kind, :string
    add_index :ticket_metadata, %i[project_id kind], unique: true

    create_table :ticket_metadata_options do |t|
      t.references :ticket_metadata, foreign_key: true, null: false, index: false
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.boolean :closed, null: false, default: false

      t.timestamps
    end
    add_index :ticket_metadata_options, %i[ticket_metadata_id name], unique: true

    add_reference :ticket_metadata_values, :ticket_metadata_option, foreign_key: true

    [MigrationMetadata, MigrationOption, MigrationValue].each(&:reset_column_information)
    remove_duplicated_values
    MigrationProject.find_each { |project| create_default_options(project) }
    convert_values_to_options
    set_default_status

    # 自動で付く名前は PostgreSQL の上限（63 文字）を超えるため、短い名前を指定する
    add_index :ticket_metadata_values, %i[ticket_id ticket_metadata_id],
              unique: true, name: "index_ticket_metadata_values_on_ticket_and_metadata"
    remove_index :ticket_metadata_values, :ticket_id
    remove_column :ticket_metadata_values, :value
  end

  def down
    add_column :ticket_metadata_values, :value, :string
    MigrationValue.reset_column_information
    MigrationOption.find_each do |option|
      MigrationValue.where(ticket_metadata_option_id: option.id).update_all(value: option.name)
    end

    add_index :ticket_metadata_values, :ticket_id
    remove_index :ticket_metadata_values, %i[ticket_id ticket_metadata_id]
    remove_reference :ticket_metadata_values, :ticket_metadata_option, foreign_key: true
    drop_table :ticket_metadata_options
    remove_index :ticket_metadata, %i[project_id kind]
    remove_column :ticket_metadata, :kind
  end

private

  # 1 チケット 1 項目につき 1 件にする。画面には id が最大の値が表示されていたので、それを残す。
  def remove_duplicated_values
    latest_ids = MigrationValue.group(:ticket_id, :ticket_metadata_id).maximum(:id).values
    MigrationValue.where.not(id: latest_ids).delete_all
  end

  def create_default_options(project)
    DEFAULTS.each do |kind, default|
      metadata = MigrationMetadata.where(project_id: project.id, name: default[:name], kind: nil).order(:id).first ||
                 MigrationMetadata.new(project_id: project.id, name: default[:name])
      metadata.update!(kind: kind)
      default[:options].each_with_index do |name, i|
        MigrationOption.create!(ticket_metadata_id: metadata.id, name: name, position: i + 1,
                                closed: kind == "status" && name == CLOSED_OPTION)
      end
    end
  end

  def convert_values_to_options
    MigrationValue.where.not(value: nil).find_each do |value|
      name = value.value.strip
      next if name.blank?

      # 大文字・小文字の違いなどは DB の照合順序に任せ、一意インデックスと同じ基準で探す
      options = MigrationOption.where(ticket_metadata_id: value.ticket_metadata_id)
      option = options.find_by(name: name) ||
               options.create!(name: name, position: options.maximum(:position).to_i + 1)
      value.update_columns(ticket_metadata_option_id: option.id)
    end
  end

  # ステータスは必須になるので、未入力のチケットは最初の選択肢（未着手）にする
  def set_default_status
    MigrationMetadata.where(kind: "status").find_each do |metadata|
      default_option = MigrationOption.where(ticket_metadata_id: metadata.id).order(:position).first
      MigrationValue.where(ticket_metadata_id: metadata.id, ticket_metadata_option_id: nil)
                    .update_all(ticket_metadata_option_id: default_option.id)

      with_status = MigrationValue.where(ticket_metadata_id: metadata.id).select(:ticket_id)
      MigrationTicket.where(project_id: metadata.project_id).where.not(id: with_status).pluck(:id).each do |ticket_id|
        MigrationValue.create!(ticket_id: ticket_id, ticket_metadata_id: metadata.id,
                               ticket_metadata_option_id: default_option.id)
      end
    end
  end
end
