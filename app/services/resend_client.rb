require "net/http"

# Minimal client for the Resend REST API (https://resend.com/docs/api-reference).
# The API key comes from 系统设置 → 邮件 (encrypted) or RESEND_API_KEY.
class ResendClient
  API = URI("https://api.resend.com")
  Error = Class.new(StandardError)

  def initialize(api_key = Setting.get("mail.resend_api_key"))
    raise Error, "还没有填写 Resend API Key" if api_key.blank?
    @api_key = api_key
  end

  def send_email(payload) = request(Net::HTTP::Post, "/emails", payload)
  def domains = request(Net::HTTP::Get, "/domains").fetch("data", [])

  private

  def request(klass, path, body = nil)
    req = klass.new(path, "Authorization" => "Bearer #{@api_key}", "Content-Type" => "application/json", "User-Agent" => "RisingSites/1.0")
    req.body = body.to_json if body
    res = Net::HTTP.start(API.host, API.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |http| http.request(req) }
    data = res.body.present? ? JSON.parse(res.body) : {}
    raise Error, "Resend #{res.code}: #{data['message'] || res.message}" unless res.is_a?(Net::HTTPSuccess)
    data
  rescue JSON::ParserError
    raise Error, "Resend #{res.code}: unexpected response"
  end
end
