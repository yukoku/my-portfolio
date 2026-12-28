# LocalLlm の代わり。respond_with で決めた応答を返し、受け取った指示を requests に残す
class FakeLocalLlm
  attr_reader :requests

  def initialize
    @requests = []
    @response = { "has_work" => false, "tickets" => [] }
  end

  def respond_with(*tickets)
    blank = %w[title description assignee attribute priority deadline_words due_on].index_with(nil)
    @response = { "has_work" => true, "tickets" => tickets.map { |ticket| blank.merge(ticket.stringify_keys) } }
  end

  def fail_with(error)
    @error = error
  end

  def generate_json(**request)
    @requests << request
    raise @error if @error

    @response
  end
end
