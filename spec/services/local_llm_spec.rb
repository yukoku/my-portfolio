require 'rails_helper'

RSpec.describe LocalLlm do
  # 1 回だけ応答する HTTP サーバーを立て、受け取ったリクエストの本文を返す
  def with_server(status, body)
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new do
      socket = server.accept
      length = 0
      while (line = socket.gets.chomp) != ""
        length = line.split(": ").last.to_i if line.downcase.start_with?("content-length")
      end
      request = JSON.parse(socket.read(length))
      socket.write("HTTP/1.1 #{status} X\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
      socket.close
      request
    end
    yield described_class.new(url: "http://127.0.0.1:#{server.addr[1]}")
    thread.value
  ensure
    server.close
  end

  def generate(llm)
    llm.generate_json(system: "指示", prompt: "メモ", schema: { type: "object" })
  end

  def chat_response(content, done_reason: "stop")
    { message: { content: content }, done_reason: done_reason }.to_json
  end

  it "returns the JSON written by the model" do
    request = with_server(200, chat_response('{"a": 1}')) { |llm| expect(generate(llm)).to eq("a" => 1) }
    expect(request).to include("model" => LocalLlm::MODEL, "format" => { "type" => "object" }, "stream" => false)
    expect(request["messages"].pluck("content")).to eq(%w[指示 メモ])
  end

  it "rejects a response that was cut off or is not JSON" do
    [chat_response('{"a": 1}', done_reason: "length"), chat_response('{"a"')].each do |body|
      with_server(200, body) { |llm| expect { generate(llm) }.to raise_error(LocalLlm::InvalidResponse) }
    end
  end

  it "is unavailable when the model is missing or the server is down" do
    with_server(404, '{"error":"model not found"}') do |llm|
      expect { generate(llm) }.to raise_error(LocalLlm::Unavailable, /model not found/)
    end
    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    expect { generate(described_class.new(url: "http://127.0.0.1:#{port}")) }.to raise_error(LocalLlm::Unavailable)
  end
end
