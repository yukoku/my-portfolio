# チケットの意味のベクトルを、タイトルか説明が変わるたびに作り直す
module TicketEmbeddable
  extend ActiveSupport::Concern

  SIMILAR_LIMIT = 5
  # コサイン距離（0 が同じ意味）の上限。シードの「ネットショップ開発」のチケットで確かめて決めた
  SIMILAR_MAX_DISTANCE = 0.5

  included do
    has_one :ticket_embedding, dependent: :destroy
    after_commit :embed_later, on: %i[create update], unless: :embedding_current?
  end

  class_methods do
    # ベクトルがない、または古いチケットの分をまとめて作り、作った件数を返す
    def embed_outdated
      includes(:ticket_embedding).in_batches(of: TextEmbedder::BATCH_SIZE).sum do |batch|
        outdated = batch.reject(&:embedding_current?)
        vectors = TextEmbedder.instance.embed(outdated.map(&:embedding_source))
        outdated.zip(vectors) { |ticket, vector| ticket.store_embedding(vector, ticket.embedding_digest) }
        outdated.size
      end
    end
  end

  def embed
    return if embedding_current?

    digest = embedding_digest
    store_embedding(TextEmbedder.instance.embed([embedding_source]).first, digest)
  end

  # 計算している間に内容が変わっていたら保存しない（変更後の内容のベクトルは、その変更のジョブが作る）
  def store_embedding(vector, digest)
    with_lock do
      next unless embedding_digest == digest

      (ticket_embedding || build_ticket_embedding).update!(embedding: vector, source_digest: digest)
    end
  end

  def embedding_current?
    ticket_embedding&.source_digest == embedding_digest
  end

  def embedding_source
    [title, description].compact_blank.join("\n")
  end

  # モデルを変えたときも作り直しの対象になるよう、モデル名を含める
  def embedding_digest
    Digest::SHA256.hexdigest([TextEmbedder::MODEL, TextEmbedder::REVISION, embedding_source].join("\n"))
  end

  # 同じプロジェクトの中で、意味が近いチケット
  def similar_tickets
    return [] unless ticket_embedding

    TicketEmbedding.nearest_tickets(ticket_embedding.embedding, among: project.tickets.where.not(id: id),
                                                                limit: SIMILAR_LIMIT, max_distance: SIMILAR_MAX_DISTANCE)
  end

  private

  def embed_later
    TicketEmbeddingJob.perform_later(self)
  end
end
