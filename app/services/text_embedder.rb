# 文章を「意味」を表すベクトルに変える。意味が近い文章ほど、ベクトルのコサイン距離が小さくなる。
# 外部の API は使わず、モデルをアプリの中で動かす。モデルのファイルは初回だけダウンロードして CACHE_DIR に置く。
class TextEmbedder
  MODEL = "Xenova/multilingual-e5-small".freeze
  REVISION = "main".freeze
  DIMENSIONS = 384
  BATCH_SIZE = 16
  CACHE_DIR = Rails.root.join("tmp/models").to_s

  # モデルをダウンロードできない、または読み込めない
  class Unavailable < StandardError; end

  class << self
    attr_writer :instance

    # モデルの読み込みには時間がかかるので、プロセスごとに 1 つを使い回す
    def instance
      @instance ||= new
    end
  end

  def initialize
    @mutex = Mutex.new
  end

  # E5 系のモデルは、検索する側とされる側で決まった接頭辞を付けて使う
  def embed_query(text)
    embed(["query: #{text}"]).first
  end

  def embed_passages(texts)
    embed(texts.map { |text| "passage: #{text}" })
  end

  private

  def embed(texts)
    texts.each_slice(BATCH_SIZE).flat_map do |batch|
      pipeline.call(batch, pooling: "mean", normalize: true)
    end
  end

  def pipeline
    @pipeline || @mutex.synchronize { @pipeline ||= load_pipeline }
  end

  def load_pipeline
    Informers.pipeline("feature-extraction", MODEL, revision: REVISION, quantized: true,
                                                    cache_dir: CACHE_DIR, progress_callback: nil)
  rescue StandardError => e
    raise Unavailable, "#{MODEL} could not be loaded: #{e.class} #{e.message}"
  end
end
