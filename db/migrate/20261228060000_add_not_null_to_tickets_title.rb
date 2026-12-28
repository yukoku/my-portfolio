class AddNotNullToTicketsTitle < ActiveRecord::Migration[7.0]
  PLACEHOLDER_TITLE = "(タイトルなし)".freeze

  # アプリ側のモデル変更に影響されないよう、マイグレーション専用のモデルを使う
  class MigrationTicket < ActiveRecord::Base
    self.table_name = "tickets"
  end

  def up
    # 既存のタイトルなしチケットは削除せず、仮のタイトルを入れて残す。
    # 全角スペースなども対象にするため、モデルの presence と同じ blank? で判定する。
    MigrationTicket.select(:id, :title).find_each do |ticket|
      ticket.update_columns(title: PLACEHOLDER_TITLE) if ticket.title.blank?
    end

    change_column_null :tickets, :title, false
  end

  # 仮のタイトルは元に戻さない（元が NULL か空文字かを区別できないため）
  def down
    change_column_null :tickets, :title, true
  end
end
