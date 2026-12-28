# ログイン後に表示する、ユーザー自身の期限と参加プロジェクトの進捗
class Dashboard
  DUE_SOON_DAYS = 7
  TICKET_LIMIT = 10

  ProjectProgress = Struct.new(:project, :total, :finished, :overdue, keyword_init: true) do
    # 未完了が残っているのに 100% と表示しないよう切り捨てる
    def percentage
      total.zero? ? 0 : finished * 100 / total
    end
  end

  def initialize(user, today: Time.zone.today)
    @user = user
    @today = today
  end

  # 期限切れ: 期日が昨日以前の未完了チケット（当日はまだ期限内）
  def overdue_tickets
    @overdue_tickets ||= my_unfinished_tickets.where(due_on: ...@today)
  end

  # 期限間近: 期日が今日から DUE_SOON_DAYS 日後までの未完了チケット
  def due_soon_tickets
    @due_soon_tickets ||= my_unfinished_tickets.where(due_on: @today..(@today + DUE_SOON_DAYS))
  end

  def project_progresses
    @project_progresses ||= begin
      tickets = Ticket.where(project_id: projects.map(&:id))
      totals = tickets.group(:project_id).count
      unfinished = tickets.unfinished.group(:project_id).count
      overdue = tickets.unfinished.where(due_on: ...@today).group(:project_id).count

      projects.map do |project|
        total = totals.fetch(project.id, 0)
        ProjectProgress.new(project: project, total: total,
                            finished: total - unfinished.fetch(project.id, 0),
                            overdue: overdue.fetch(project.id, 0))
      end
    end
  end

  private

  # 招待を承諾していない、または外されたプロジェクトのチケットは、担当でも開けないので含めない。
  # admin はすべてのチケットを開けるので絞り込まない。
  def my_unfinished_tickets
    tickets = @user.assigned_tickets
    tickets = tickets.where(project_id: @user.accepted_projects.select(:id)) unless @user.admin?
    tickets.unfinished.includes(:project).order(:due_on, :id)
  end

  # 期日のないプロジェクトは最後に並べる
  def projects
    @projects ||= @user.accepted_projects.distinct.sort_by { |p| [p.due_on ? 0 : 1, p.due_on || @today, p.id] }
  end
end
