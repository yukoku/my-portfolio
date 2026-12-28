# 編集フォームからの更新。フォームを開いた後に他の人が保存していたら上書きせず、
# 相手の変更を取り込んだ状態のチケットを返して、もう一度確認してもらう
class TicketUpdate
  Conflict = Struct.new(:change, :history, :latest, :kept_mine, keyword_init: true)

  MAX_ATTEMPTS = 3

  attr_reader :ticket, :conflicts

  def initialize(ticket, params)
    @ticket = ticket
    @params = params.to_h.with_indifferent_access
    @base_version = @params.delete(:lock_version).presence&.to_i
    @new_files = Array(@params.delete(:attached_files)).compact_blank
    @conflicts = []
  end

  def save
    attempts = 0
    begin
      attempts += 1
      assign_params(@ticket)
      assign_new_files
      # 最初の 1 回だけフォームの版で確認する。再試行は、履歴に残る変更がないと確認した後に行う
      @ticket.lock_version = @base_version if @base_version && attempts == 1
      @ticket.save
    rescue ActiveRecord::StaleObjectError
      checked_version = @ticket.lock_version
      @ticket = Ticket.find(@ticket.id)
      return merge_latest_changes(checked_version) if changed_since?(checked_version)
      raise if attempts >= MAX_ATTEMPTS

      retry
    end
  end

  def conflict?
    @conflicts.any?
  end

  # 競合時、選び直しが必要なファイルがあるか（ブラウザはファイルの選択を復元できない）
  def files_discarded?
    conflict? && @new_files.any?
  end

  private

  def changed_since?(version)
    # 版を送ってこない更新は、渡された項目だけを書き換えるので最新の状態に適用してよい
    @base_version && @ticket.ticket_histories.since_version(version).exists?
  end

  def assign_params(ticket)
    params = @params.deep_dup
    link_existing_metadata_values(ticket, params)
    ticket.assign_attributes(params)
  end

  # フォームを開いた後に他の人が作った値を、二重に作らず更新する
  def link_existing_metadata_values(ticket, params)
    values = params[:ticket_metadata_values_attributes]
    return if values.blank?

    existing_ids = ticket.ticket_metadata_values.to_h { |value| [value.ticket_metadata_id, value.id] }
    (values.respond_to?(:values) ? values.values : values).each do |value|
      next if value[:id].present?

      existing_id = existing_ids[value[:ticket_metadata_id].to_i]
      value[:id] = existing_id if existing_id
    end
  end

  # 代入は既存のファイルを置き換えるので、既存の分も含めて渡す
  def assign_new_files
    return if @new_files.empty?

    @ticket.attached_files = @ticket.attached_files.blobs.to_a + @new_files
  end

  def merge_latest_changes(version)
    histories = @ticket.ticket_histories.since_version(version).includes(:user).order(:id).to_a
    assign_params(@ticket)
    states = @ticket.field_states.index_by(&:field)

    entries = histories.flat_map { |history| history.changes_list.map { |change| [change, history] } }
    @conflicts = entries.group_by { |change, _| change.field }.map do |field, field_entries|
      build_conflict(states[field], field_entries)
    end
    false
  end

  def build_conflict(state, entries)
    original = entries.first.first.before
    last_change, last_history = entries.last
    # 自分が変えていない項目は、相手の変更をそのまま取り込む
    kept_mine = state.present? && state.changed? && state.after != original
    restore(state.field) if state&.changed? && !kept_mine
    Conflict.new(change: last_change, history: last_history,
                 latest: state ? state.before : last_change.after, kept_mine: kept_mine)
  end

  def restore(field)
    if field.start_with?("metadata:")
      metadata_id = field.delete_prefix("metadata:").to_i
      @ticket.ticket_metadata_values.find { |value| value.ticket_metadata_id == metadata_id }.restore_attributes
    else
      @ticket.restore_attributes([field])
    end
  end
end
