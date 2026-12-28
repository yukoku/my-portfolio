class Ticket < ApplicationRecord
  include TicketChangeTracking
  include TicketEmbeddable

  belongs_to :project
  belongs_to :assignee, class_name: "User", optional: true
  belongs_to :creator, class_name: "User", optional: true
  has_many_attached :attached_files
  has_many :comments, -> { order(:id) }, dependent: :destroy, inverse_of: :ticket
  has_many :ticket_metadata_values, dependent: :destroy, inverse_of: :ticket
  accepts_nested_attributes_for :ticket_metadata_values, allow_destroy: true
  validates :title, presence: true
  # 期限を過ぎたチケットも更新できるよう、期日を変えたときだけ確認する
  validates_date :due_on, on_or_after: lambda { Time.zone.today }, allow_blank: true, if: :due_on_changed?
  validate :validate_file_size
  validate :validate_file_count
  before_create :set_default_status

  # 「完了」扱いのステータスのチケットと、それ以外のチケット
  scope :closed, -> { where(id: TicketMetadataValue.ticket_ids_for(TicketMetadataOption.where(closed: true))) }
  scope :not_closed, -> { where.not(id: TicketMetadataValue.ticket_ids_for(TicketMetadataOption.where(closed: true))) }
  # 検索フォーム用。"closed" なら完了、"not_closed" なら未完了に絞る
  scope :completion, lambda { |state|
    case state
    when "closed" then closed
    when "not_closed" then not_closed
    end
  }
  # 指定した選択肢（id）が設定されているチケット
  scope :with_metadata_option, ->(option_id) { where(id: TicketMetadataValue.ticket_ids_for(option_id)) }
  # 一覧で status_option などを N+1 なしで使うための読み込み
  scope :with_metadata, -> { preload(ticket_metadata_values: %i[ticket_metadata ticket_metadata_option]) }

  # attribute_option / status_option / priority_option とその代入メソッド。
  # 代入した値はチケットの save で一緒に保存される。
  # with_status_option(id) などのスコープは検索フォームから使う。
  TicketMetadata::DEFAULT_OPTIONS.each_key do |kind|
    scope "with_#{kind}_option", ->(option_id) { with_metadata_option(option_id) }

    define_method("#{kind}_option") { metadata_value_for(kind)&.ticket_metadata_option }

    define_method("#{kind}_option=") do |option|
      if (value = metadata_value_for(kind))
        value.ticket_metadata_option = option
      elsif option
        raise ArgumentError, "#{option.name} is not a #{kind} option" unless option.ticket_metadata.kind == kind

        ticket_metadata_values.build(ticket_metadata: option.ticket_metadata, ticket_metadata_option: option)
      end
    end
  end

  def closed?
    status_option&.closed? || false
  end

  # まだ値のない項目の分を build する（フォーム表示用）
  def build_missing_metadata_values
    existing_ids = ticket_metadata_values.map(&:ticket_metadata_id)
    project.ticket_metadata.includes(:options).where.not(id: existing_ids).each do |metadata|
      ticket_metadata_values.build(ticket_metadata: metadata, ticket_metadata_option: metadata.default_option)
    end
  end

  # ransack 4 以降は検索可能な属性・関連を明示する必要がある
  def self.ransackable_attributes(_auth_object = nil)
    %w[title description due_on assignee_id]
  end

  def self.ransackable_scopes(_auth_object = nil)
    %w[completion] + TicketMetadata::DEFAULT_OPTIONS.keys.map { |kind| "with_#{kind}_option" }
  end

  # これがないと、選択肢の id "1" が true に変換されてしまう
  def self.ransackable_scopes_skip_sanitize_args
    ransackable_scopes
  end

  def self.ransackable_associations(_auth_object = nil)
    []
  end

  # 操作した本人と、チケットを閲覧できないユーザー（招待未承諾・除外済み）には通知しない
  def notifiable?(user, actor:)
    user.present? && user != actor && project.accessible_by?(user)
  end

private

  def metadata_value_for(kind)
    ticket_metadata_values.find { |value| value.ticket_metadata&.kind == kind }
  end

  def set_default_status
    return if metadata_value_for("status")

    self.status_option = project.ticket_metadata.find_by(kind: "status")&.default_option
  end

  def validate_file_size
    return unless attached_files.attached?
    attached_files.each do |file|
      if file.blob.byte_size > 512.kilobytes
        errors.add(:file, I18n.t("errors.messages.file_too_large", file_size: "512Kbyte"))
      end
    end
  end

  def validate_file_count
    return unless attached_files.attached?
    if attached_files.count > 10
      errors.add(:file, I18n.t("errors.messages.file_too_many", file_count: 10))
    end
  end
end
