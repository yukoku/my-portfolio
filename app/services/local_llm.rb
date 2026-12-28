require "net/http"

# 手元で動く文章生成 AI。docker-compose の ollama サービスでモデルを動かすので、料金はかからず、
# 渡した文章が外部に送られることもない。モデルは rails llm:pull で一度だけダウンロードする。
class LocalLlm
  MODEL = "huggingface.co/unsloth/gemma-4-E2B-it-GGUF:Q4_K_M".freeze
  URL = ENV.fetch("OLLAMA_URL", "http://ollama:11434").freeze
  # 指示、入力、出力を合わせたトークン数の上限と、そのうち出力に使える数
  CONTEXT_TOKENS = 8192
  MAX_OUTPUT_TOKENS = 3000
  # CPU だけで動かすと 1 回に数十秒かかる。最初の 1 回はモデルの読み込みも含む
  READ_TIMEOUT = 5.minutes
  PULL_TIMEOUT = 1.hour

  # ollama につながらない、またはモデルがまだない
  class Unavailable < StandardError; end
  # 応答が途中で切れているなど、結果として使えない
  class InvalidResponse < StandardError; end

  class << self
    attr_writer :instance

    def instance
      @instance ||= new
    end
  end

  def initialize(url: URL)
    @url = url
  end

  # schema（JSON Schema）に沿った応答を Hash で返す
  def generate_json(system:, prompt:, schema:)
    body = post("/api/chat", READ_TIMEOUT,
                model: MODEL, stream: false, think: false, format: schema,
                messages: [{ role: "system", content: system }, { role: "user", content: prompt }],
                options: { temperature: 0, num_ctx: CONTEXT_TOKENS, num_predict: MAX_OUTPUT_TOKENS })
    raise InvalidResponse, "stopped by #{body['done_reason']}" unless body["done_reason"] == "stop"

    parse(body.dig("message", "content"))
  end

  def pull
    post("/api/pull", PULL_TIMEOUT, model: MODEL, stream: false)
  end

  private

  def post(path, read_timeout, **payload)
    uri = URI.join(@url, path)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                                   open_timeout: 5, read_timeout: read_timeout, max_retries: 0) do |http|
      http.post(uri.path, payload.to_json, "Content-Type" => "application/json")
    end
    raise Unavailable, "#{uri} returned #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    parse(response.body)
  rescue SystemCallError, SocketError, IOError, Timeout::Error => e
    raise Unavailable, "#{uri} is not available: #{e.class} #{e.message}"
  end

  def parse(json)
    JSON.parse(json.to_s)
  rescue JSON::ParserError => e
    raise InvalidResponse, e.message
  end
end
