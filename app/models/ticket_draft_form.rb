# 下書きの確認画面。選ばれた下書きを、直した内容でまとめてチケットにする
class TicketDraftForm
  FIELDS = %i[title description assignee_id due_on attribute_option_id priority_option_id].freeze
  Row = Struct.new(:index, :ticket, :selected, :deadline_words, keyword_init: true)

  # params は画面から送られた { "下書きの番号" => 入力 }。nil なら AI の下書きをそのまま表示する
  def initialize(batch, params = nil)
    @batch = batch
    @params = params
  end

  def rows
    @rows ||= @batch.drafts.each_with_index.map do |draft, index|
      input = @params ? @params[index.to_s] || {} : draft.merge("selected" => "1")
      Row.new(index: index, ticket: build_ticket(input), selected: input["selected"] == "1",
              deadline_words: draft["deadline_words"])
    end
  end

  def selected_tickets
    rows.select(&:selected).map(&:ticket)
  end

  def members
    @members ||= @batch.project.accepted_users.order(:name).to_a
  end

  def options(kind)
    @options ||= {}
    @options[kind] ||= @batch.project.metadata_options(kind).includes(:ticket_metadata).to_a
  end

  # 1 件でも登録できないものがあれば、どれも登録しない。
  # 別の画面で登録済みなら ActiveRecord::RecordNotFound になり、二重には登録されない
  def save
    tickets = selected_tickets
    # すべての下書きのエラーを表示するため、途中で止めずに確認する
    return false if tickets.empty? || tickets.map(&:valid?).include?(false)

    @batch.with_lock do
      tickets.each(&:save!)
      @batch.destroy!
    end
    true
  end

  private

  def build_ticket(input)
    ticket = Ticket.new(project: @batch.project, creator: @batch.user, due_on: input["due_on"],
                        title: input["title"], description: input["description"],
                        assignee: find(members, input["assignee_id"]))
    ticket.attribute_option = find(options("attribute"), input["attribute_option_id"])
    ticket.priority_option = find(options("priority"), input["priority_option_id"])
    ticket
  end

  def find(records, id)
    records.find { |record| record.id == id.to_i }
  end
end
