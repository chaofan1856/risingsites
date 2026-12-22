require "net/http"

# Minimal client for the Stripe REST API (https://docs.stripe.com/api). The secret key comes
# from 后台 → 会员收费 (encrypted) or STRIPE_SECRET_KEY. Card details never reach this site:
# people pay on Stripe's own page (Checkout) and manage the plan on another (the portal).
class StripeClient
  API = URI("https://api.stripe.com")
  VERSION = "2026-12-16.endive".freeze
  NET_ERRORS = [ SocketError, SystemCallError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, EOFError ].freeze

  class Error < StandardError
    attr_reader :code

    def initialize(message, code = nil)
      super(message)
      @code = code
    end

    def missing? = code == "resource_missing"
  end

  def initialize(key = Setting.get("billing.stripe_secret_key"))
    raise Error, "还没有填写 Stripe 密钥" if key.blank?
    @key = key
  end

  def get(path, params = {}) = request(Net::HTTP::Get, params.empty? ? path : "#{path}?#{form(params)}")
  def post(path, params = {}) = request(Net::HTTP::Post, path, params)
  def delete(path) = request(Net::HTTP::Delete, path)

  private

  def request(klass, path, params = nil)
    req = klass.new("/v1#{path}", "Authorization" => "Bearer #{@key}", "Stripe-Version" => VERSION, "User-Agent" => "RisingSites/1.0")
    if params
      req["Idempotency-Key"] = SecureRandom.uuid
      req["Content-Type"] = "application/x-www-form-urlencoded"
      req.body = form(params)
    end
    res = Net::HTTP.start(API.host, API.port, use_ssl: true, open_timeout: 10, read_timeout: 30) { |http| http.request(req) }
    data = JSON.parse(res.body.presence || "{}")
    raise Error.new("Stripe #{res.code}: #{data.dig("error", "message") || res.message}", data.dig("error", "code")) unless res.is_a?(Net::HTTPSuccess)
    data
  rescue JSON::ParserError
    raise Error, "Stripe #{res.code}: unexpected response"
  rescue *NET_ERRORS => e
    raise Error, "连接 Stripe 失败（#{e.class}）"
  end

  # Stripe takes nested form fields: a[b][0][c]=1
  def form(params) = URI.encode_www_form(flatten(params))

  def flatten(value, prefix = nil)
    case value
    when Hash then value.flat_map { |k, v| flatten(v, prefix ? "#{prefix}[#{k}]" : k.to_s) }
    when Array then value.each_with_index.flat_map { |v, i| flatten(v, "#{prefix}[#{i}]") }
    when nil then []
    else [ [ prefix, value.to_s ] ]
    end
  end
end
