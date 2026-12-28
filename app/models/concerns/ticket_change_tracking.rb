# チケットの変更を TicketHistory に残し、lock_version を確実に進める
module TicketChangeTracking
  extend ActiveSupport::Concern

  included do
    has_many :ticket_histories, dependent: :delete_all
    before_update :prepare_ticket_history
    after_update :save_ticket_history
  end

  # 未保存の変更（TicketFieldChange の配列）
  def field_changes
    field_states.select(&:changed?)
  end

  # 各項目の保存済みの値(before)と現在の値(after)
  def field_states
    attribute_states + metadata_states + attached_file_states
  end

  def remove_attached_file(attachment)
    files = attached_file_names
    attachment.purge_later
    reload
    record_history([build_state("attached_files", files.join("\n"), attached_file_names.join("\n"))])
  end

  private

  def attribute_states
    [
      build_state("title", title_in_database, title),
      build_state("assignee_id", User.find_by(id: assignee_id_in_database)&.name, assignee&.name),
      build_state("due_on", due_on_in_database, due_on),
      build_state("description", description_in_database, description)
    ]
  end

  def metadata_states
    # 読み込み済みの値だけを見る（変更があれば必ず読み込まれている）
    association(:ticket_metadata_values).target.map do |value|
      TicketFieldChange.build(field: "metadata:#{value.ticket_metadata_id}",
                              label: value.ticket_metadata.name,
                              before: value.display_value_in_database,
                              after: value.marked_for_destruction? ? nil : value.display_value)
    end
  end

  def attached_file_states
    return [] unless attachment_changes.key?("attached_files")

    [build_state("attached_files", attached_file_names.join("\n"),
                 attached_files.map { |file| file.filename.to_s }.join("\n"))]
  end

  def attached_file_names
    ActiveStorage::Attachment.where(record: self, name: "attached_files")
                             .includes(:blob).order(:id).map { |file| file.filename.to_s }
  end

  def build_state(field, before, after)
    label = self.class.human_attribute_name(field == "assignee_id" ? "assignee" : field)
    TicketFieldChange.build(field: field, label: label, before: before, after: after)
  end

  def prepare_ticket_history
    @pending_field_changes = field_changes
    # 種別などの値や添付ファイルだけが変わったときも tickets の行を更新して、
    # lock_version の確認と加算が必ず行われるようにする
    attribute_will_change!("updated_at") if related_records_changed? && !has_changes_to_save?
  end

  def related_records_changed?
    attachment_changes.any? ||
      association(:ticket_metadata_values).target.any?(&:changed_for_autosave?)
  end

  def save_ticket_history
    record_history(@pending_field_changes)
    @pending_field_changes = nil
  end

  def record_history(changes)
    return if changes.none?(&:changed?)

    ticket_histories.create!(user: Current.user, ticket_version: lock_version, details: changes.map(&:to_h))
  end
end
