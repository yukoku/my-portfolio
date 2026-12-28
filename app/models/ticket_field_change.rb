# 1 項目分の変更。担当者名や選択肢の名前が後から変わっても履歴を読めるように、
# ID ではなく変更時点の表示用の文字列を持つ
TicketFieldChange = Struct.new(:field, :label, :before, :after, keyword_init: true) do
  # ブラウザは改行を CRLF で送るので、改行コードだけの違いは変更とみなさない
  def self.build(field:, label:, before:, after:)
    new(field: field, label: label,
        before: before.to_s.gsub("\r\n", "\n"), after: after.to_s.gsub("\r\n", "\n"))
  end

  def changed?
    before != after
  end
end
