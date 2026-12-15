require "net/http"

# Minimal X (Twitter) API v2 client: posts from the site's own account. Uses OAuth 1.0a
# user context (the four keys from the X developer portal → the app → Keys and tokens),
# kept encrypted in 后台 → 社交推送 or in X_API_KEY, X_API_SECRET, X_ACCESS_TOKEN, X_ACCESS_SECRET.
class XClient
  API = URI("https://api.x.com")
  Error = Class.new(StandardError)
  KEYS = %w[x_api_key x_api_secret x_access_token x_access_secret].freeze

  def self.ready? = KEYS.all? { |k| Setting.get("social.#{k}").present? }

  def initialize(keys = KEYS.to_h { |k| [ k, Setting.get("social.#{k}") ] })
    raise Error, "还没有填齐 X 的 4 个密钥" unless KEYS.all? { |k| keys[k].present? }
    @keys = keys
  end

  # Returns the post id.
  def post(text) = request(Net::HTTP::Post, "/2/tweets", text: text).dig("data", "id")

  # The account the keys belong to, without posting anything.
  def me = request(Net::HTTP::Get, "/2/users/me").fetch("data")

  # OAuth 1.0a HMAC-SHA1 signature (https://docs.x.com/resources/fundamentals/authentication).
  # A JSON body is not part of it; query parameters are.
  def self.signature(method, url, params, consumer_secret, token_secret)
    enc = ->(s) { ERB::Util.url_encode(s.to_s) }
    pairs = params.map { |k, v| [ enc.(k), enc.(v) ] }.sort.map { |k, v| "#{k}=#{v}" }.join("&")
    base = [ method.to_s.upcase, enc.(url), enc.(pairs) ].join("&")
    Base64.strict_encode64(OpenSSL::HMAC.digest("sha1", "#{enc.(consumer_secret)}&#{enc.(token_secret)}", base))
  end

  private

  def request(klass, path, body = nil)
    req = klass.new(path, "Authorization" => authorization(klass::METHOD, "#{API}#{path}"), "User-Agent" => "RisingSites/1.0")
    if body
      req["Content-Type"] = "application/json"
      req.body = body.to_json
    end
    res = Net::HTTP.start(API.host, API.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |http| http.request(req) }
    data = JSON.parse(res.body.presence || "{}")
    unless res.is_a?(Net::HTTPSuccess)
      reason = data["detail"] || data["title"] || data.dig("errors", 0, "message") || res.message
      raise Error, "X #{res.code}：#{reason}"
    end
    data
  rescue JSON::ParserError
    raise Error, "X #{res.code}：返回内容无法识别"
  end

  def authorization(method, url)
    oauth = {
      oauth_consumer_key: @keys["x_api_key"], oauth_nonce: SecureRandom.hex(16), oauth_signature_method: "HMAC-SHA1",
      oauth_timestamp: Time.now.to_i.to_s, oauth_token: @keys["x_access_token"], oauth_version: "1.0"
    }
    oauth[:oauth_signature] = self.class.signature(method, url, oauth, @keys["x_api_secret"], @keys["x_access_secret"])
    "OAuth " + oauth.map { |k, v| %(#{k}="#{ERB::Util.url_encode(v)}") }.join(", ")
  end
end
