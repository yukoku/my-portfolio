# TextEmbedder の代わり。同じ話題の言葉を含む文章は同じ向きに、話題のない文章はどれとも違う向きにする
class FakeTextEmbedder
  TOPICS = [%w[ログイン サインイン], %w[請求書 インボイス], %w[画像 写真]].freeze

  def embed(texts)
    texts.map { |text| vector_for(text) }
  end

  private

  def vector_for(text)
    vector = Array.new(TextEmbedder::DIMENSIONS, 0.0)
    TOPICS.each_with_index { |words, i| vector[i] = 1.0 if words.any? { |word| text.include?(word) } }
    vector[-1] = 1.0 if vector.none?(&:positive?)
    vector
  end
end
