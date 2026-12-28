# チケットのタイトルと説明の「意味」を表すベクトル（pgvector）。
# tickets とは別のテーブルに置き、保存しても lock_version や変更履歴に影響しないようにする。
#
# 近似検索のインデックス（HNSW など）は付けていない。閲覧できるチケットに絞ってから全件の距離を
# 比べるので結果に漏れがなく、数万件程度までは十分に速い。
class TicketEmbedding < ApplicationRecord
  belongs_to :ticket
  has_neighbors :embedding

  # vector に意味が近い順のチケット。among に含まれるチケットだけを対象にする
  def self.nearest_tickets(vector, among:, limit:, max_distance:)
    nearest_neighbors(:embedding, vector, distance: "cosine", threshold: max_distance)
      .where(ticket_id: among.select(:id))
      .order(:ticket_id)
      .limit(limit)
      .preload(ticket: [:project, :assignee, { ticket_metadata_values: %i[ticket_metadata ticket_metadata_option] }])
      .map(&:ticket)
  end
end
