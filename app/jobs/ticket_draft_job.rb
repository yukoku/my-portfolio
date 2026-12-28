class TicketDraftJob < ApplicationJob
  # 実行前に下書きが削除された場合は、何もしない
  discard_on ActiveJob::DeserializationError

  def perform(batch)
    batch.write_drafts
  end
end
