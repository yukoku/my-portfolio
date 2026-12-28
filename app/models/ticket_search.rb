# 言葉が一致しなくても、意味が近いチケットを探す検索。ユーザーが閲覧できるチケットだけを対象にする
class TicketSearch
  LIMIT = 10
  MAX_DISTANCE = 0.2
  MAX_QUERY_LENGTH = 200

  attr_reader :query

  def initialize(user, query)
    @user = user
    @query = query.to_s.strip.first(MAX_QUERY_LENGTH)
  end

  def tickets
    @tickets ||= if query.empty?
                   []
                 else
                   TicketEmbedding.nearest_tickets(TextEmbedder.instance.embed_query(query),
                                                   among: @user.accessible_tickets,
                                                   limit: LIMIT, max_distance: MAX_DISTANCE)
                 end
  end
end
