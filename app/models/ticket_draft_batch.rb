# 1 つのメモから AI が作ったチケットの下書きのまとまり。作った本人が確認して登録すると削除する
class TicketDraftBatch < ApplicationRecord
  MAX_MEMO_LENGTH = 4000
  # サーバーの再起動でジョブが失われることがあるので、これより長く終わらなければ失敗として扱う
  TIME_LIMIT = 10.minutes
  # 確認されなかった下書きとメモを残しておく期間
  KEEP_FOR = 7.days

  belongs_to :project
  belongs_to :user

  enum :status, { pending: "pending", completed: "completed", failed: "failed" }

  # 改行を 1 文字と数えて、ブラウザの maxlength とそろえる
  normalizes :memo, with: ->(memo) { memo.gsub("\r\n", "\n").strip }
  validates :memo, presence: true, length: { maximum: MAX_MEMO_LENGTH }

  scope :expired, -> { where(created_at: ...KEEP_FOR.ago) }

  def write_drafts
    update!(drafts: TicketDraftWriter.new(project, memo).drafts, status: "completed")
  rescue LocalLlm::Unavailable, LocalLlm::InvalidResponse => e
    logger.error(e.message)
    update!(status: "failed")
  end

  def waiting?
    pending? && created_at > TIME_LIMIT.ago
  end
end
