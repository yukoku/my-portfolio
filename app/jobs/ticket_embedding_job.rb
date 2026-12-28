class TicketEmbeddingJob < ApplicationJob
  # 実行前や計算中にチケットが削除された場合は、何もしない
  discard_on ActiveJob::DeserializationError, ActiveRecord::RecordNotFound
  # すべて失敗しても、rails tickets:embed で後から作れる
  retry_on TextEmbedder::Unavailable, wait: :polynomially_longer, attempts: 5

  def perform(ticket)
    ticket.embed
  end
end
