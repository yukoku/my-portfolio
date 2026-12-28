class TicketMetadataOption < ApplicationRecord
  belongs_to :ticket_metadata, class_name: "TicketMetadata", inverse_of: :options
  has_many :ticket_metadata_values, dependent: :restrict_with_error

  validates :name, presence: true, length: { maximum: 255 },
                   uniqueness: { scope: :ticket_metadata_id, case_sensitive: false }
  validate :closed_only_for_status

  before_create :set_position
  before_destroy :keep_last_status, unless: :destroyed_by_association

  # 選択肢を 1 つ上（:up）または下（:down）に動かす
  def move(direction)
    ticket_metadata.with_lock do
      ids = ticket_metadata.options.reload.map(&:id)
      from = ids.index(id)
      to = direction.to_s == "up" ? from - 1 : from + 1
      next unless to.between?(0, ids.size - 1)

      ids[from], ids[to] = ids[to], ids[from]
      ids.each.with_index(1) { |option_id, i| self.class.where(id: option_id).update_all(position: i) }
    end
  end

private

  def closed_only_for_status
    errors.add(:closed, :invalid) if closed? && !ticket_metadata&.status?
  end

  def set_position
    self.position = ticket_metadata.options.maximum(:position).to_i + 1 unless position.positive?
  end

  # ステータスは必須なので、選択肢を 0 件にはできない
  def keep_last_status
    return if !ticket_metadata.status? || ticket_metadata.options.where.not(id: id).exists?

    errors.add(:base, :last_status)
    throw :abort
  end
end
