# 言葉が一致しなくても、意味が近いチケットを探す検索。ユーザーが閲覧できるチケットだけを対象にする
class TicketSearch
  LIMIT = 10
  # 検索の言葉は短く、チケットの文章との距離が大きくなりやすいので、似ているチケットより緩くする
  MAX_DISTANCE = 0.7
  MAX_QUERY_LENGTH = 200

  attr_reader :query

  def initialize(user, query, project_id: nil)
    @user = user
    @project_id = project_id
    @query = query.to_s.strip.first(MAX_QUERY_LENGTH)
  end

  def tickets
    @tickets ||= if query.empty?
                   []
                 else
                   TicketEmbedding.nearest_tickets(TextEmbedder.instance.embed([query]).first,
                                                   among: searchable_tickets,
                                                   limit: LIMIT, max_distance: MAX_DISTANCE)
                 end
  end

  # 絞り込みに選べるプロジェクト
  def projects
    @projects ||= (@user.admin? ? Project.all : @user.accepted_projects.distinct).order(:name, :id)
  end

  # 閲覧できないプロジェクトの id が渡された場合は、選択なしとして扱う
  def project
    @project ||= projects.find_by(id: @project_id) if @project_id.present?
  end

  private

  def searchable_tickets
    project ? project.tickets : @user.accessible_tickets
  end
end
