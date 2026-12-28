class TicketMetadataValue < ApplicationRecord
  belongs_to :ticket_metadata
  belongs_to :ticket
  belongs_to :ticket_metadata_option, optional: true

  validates :ticket_metadata_id, uniqueness: { scope: :ticket_id }
  validate :metadata_belongs_to_project
  validate :option_belongs_to_metadata
  validates :ticket_metadata_option, presence: true, if: -> { ticket_metadata&.status? }

  # 指定した選択肢が設定されているチケットの id（サブクエリ用）
  def self.ticket_ids_for(option)
    where(ticket_metadata_option_id: option).select(:ticket_id)
  end

  # 変更履歴に残す表示用の文字列
  def display_value
    ticket_metadata_option&.name
  end

  def display_value_in_database
    TicketMetadataOption.find_by(id: ticket_metadata_option_id_in_database)&.name
  end

private

  def metadata_belongs_to_project
    return if ticket_metadata.nil? || ticket.nil? || ticket_metadata.project_id == ticket.project_id

    errors.add(:ticket_metadata, :invalid)
  end

  # 存在しない選択肢の id も、外部キー違反ではなく入力エラーにする
  def option_belongs_to_metadata
    return if ticket_metadata_option_id.nil? || ticket_metadata_option&.ticket_metadata_id == ticket_metadata_id

    errors.add(:ticket_metadata_option, :invalid)
  end
end
