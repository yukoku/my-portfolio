class TicketMetadata < ApplicationRecord
  belongs_to :project
  # 選択肢は値から参照されているので、値を先に削除する
  has_many :ticket_metadata_values, dependent: :destroy
  has_many :options, -> { order(:position, :id) },
           class_name: "TicketMetadataOption", dependent: :destroy, inverse_of: :ticket_metadata

  # デフォルトの項目と選択肢（I18n の ticket.<項目>.<選択肢>）。項目は名前ではなく kind で区別する。
  DEFAULT_OPTIONS = {
    "attribute" => %w[bug feature support environment document],
    "status" => %w[todo doing done],
    "priority" => %w[very_high high normal low very_low]
  }.freeze
  CLOSED_OPTION = "done".freeze

  validates :kind, uniqueness: { scope: :project_id }, inclusion: { in: DEFAULT_OPTIONS.keys }, allow_nil: true

  def self.default_setting(project_id)
    DEFAULT_OPTIONS.each do |kind, options|
      metadata = create!(project_id: project_id, kind: kind, name: I18n.t("activerecord.attributes.ticket.#{kind}"))
      options.each.with_index(1) do |option, position|
        metadata.options.create!(name: I18n.t("ticket.#{kind}.#{option}"), position: position,
                                 closed: kind == "status" && option == CLOSED_OPTION)
      end
    end
  end

  def status?
    kind == "status"
  end

  # 新しいチケットに最初から設定する選択肢。必須項目のステータスだけが持つ。
  def default_option
    return unless status?

    options.find { |option| !option.closed? } || options.first
  end
end
