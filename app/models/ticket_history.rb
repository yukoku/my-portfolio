# チケットの 1 回の更新で変わった項目の記録
class TicketHistory < ApplicationRecord
  belongs_to :ticket
  belongs_to :user, optional: true

  scope :newest_first, -> { order(id: :desc) }
  scope :since_version, ->(version) { where("ticket_version > ?", version) }

  def changes_list
    details.map { |detail| TicketFieldChange.new(**detail.symbolize_keys) }
  end
end
