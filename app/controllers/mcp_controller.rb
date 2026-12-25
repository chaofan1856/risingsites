# The Model Context Protocol over HTTP (JSON-RPC, one JSON answer per request, no open streams).
# What an assistant can do here is in AgentTools.
class McpController < ActionController::API
  VERSIONS = %w[2025-11-25 2025-06-18 2025-03-26].freeze
  MAX_BYTES = 1.megabyte
  PER_MINUTE = 120

  before_action { response.headers["Cache-Control"] = "no-store" }
  rate_limit to: 300, within: 1.minute, only: :create, with: -> { head :too_many_requests }
  before_action :require_key, only: :create

  def create
    return head(:content_too_large) if request.content_length.to_i > MAX_BYTES || request.raw_post.bytesize > MAX_BYTES
    message = JSON.parse(request.raw_post)
    return render(json: failure(nil, -32600, "Invalid request"), status: :bad_request) unless message.is_a?(Hash) || (message.is_a?(Array) && message.size.between?(1, 20) && message.all?(Hash))
    answers = Array.wrap(message).filter_map { |m| answer(m) }
    return head(:accepted) if answers.empty?
    render json: message.is_a?(Array) ? answers : answers.first
  rescue JSON::ParserError
    render json: failure(nil, -32700, "Parse error"), status: :bad_request
  end

  def unsupported
    response.headers["Allow"] = "POST"
    head :method_not_allowed
  end

  private

  def require_key
    @key = AgentKey.authenticate(request.authorization)
    unless @key
      response.headers["WWW-Authenticate"] = %(Bearer resource_metadata="#{agent_resource_url}/mcp"#{', error="invalid_token"' if request.authorization.present?})
      return render(json: { error: "Sign in first" }, status: :unauthorized)
    end
    used = Rails.cache.increment([ "mcp", @key.id, Time.current.to_i / 60 ], 1, expires_in: 2.minutes) || 1
    head :too_many_requests if used > PER_MINUTE
  end

  # nil for notifications and for answers to us, which need no reply.
  def answer(message)
    id = message["id"]
    return if id.nil? || !message["method"].is_a?(String)
    params = message["params"].is_a?(Hash) ? message["params"] : {}
    case message["method"]
    when "initialize"
      success(id, protocolVersion: params["protocolVersion"].presence_in(VERSIONS) || VERSIONS.first, capabilities: { tools: { listChanged: false } },
                  serverInfo: { name: "risingsites", title: "RisingSites 飞网", version: "1.0.0" }, instructions: AgentTools::INSTRUCTIONS)
    when "ping" then success(id)
    when "tools/list" then success(id, tools: AgentTools.list)
    when "tools/call"
      return failure(id, -32602, "Unknown tool") unless AgentTools.known?(params["name"])
      success(id, **call_tool(params["name"], params["arguments"] || {}))
    else failure(id, -32601, "Method not found")
    end
  end

  # A refused call goes back as a tool result, so the assistant can read why and correct it.
  def call_tool(name, arguments)
    result = AgentTools.new(@key).call(name, arguments)
    { content: [ { type: "text", text: JSON.generate(result) } ], isError: false }
  rescue AgentTools::Refused, AgentChange::Invalid => e
    { content: [ { type: "text", text: e.message } ], isError: true }
  end

  def success(id, **result) = { jsonrpc: "2.0", id: id, result: result }
  def failure(id, code, message) = { jsonrpc: "2.0", id: id, error: { code: code, message: message } }
end
