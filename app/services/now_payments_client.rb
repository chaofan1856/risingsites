require "net/http"

# Minimal client for NOWPayments (https://documenter.getpostman.com/view/7907941/2s93JusNJt),
# which takes cryptocurrency for us on its own page. The key comes from 后台 → 会员收费
# (encrypted) or NOWPAYMENTS_API_KEY. The sandbox has its own account and keys.
class NowPaymentsClient
  LIVE = "api.nowpayments.io".freeze
  SANDBOX = "api-sandbox.nowpayments.io".freeze
  NET_ERRORS = StripeClient::NET_ERRORS
  Error = Class.new(StandardError)

  def initialize(key = Setting.get("billing.crypto_api_key"), sandbox: Setting.get("billing.crypto_sandbox"))
    raise Error, "还没有填写 NOWPayments 密钥" if key.blank?
    @key = key
    @host = sandbox ? SANDBOX : LIVE
  end

  def invoice(params) = request(Net::HTTP::Post, "/invoice", params)
  def payment(id) = request(Net::HTTP::Get, "/payment/#{Integer(id.to_s, 10)}")
  def coins = request(Net::HTTP::Get, "/merchant/coins")["selectedCurrencies"] || []
  def minimum(coin) = request(Net::HTTP::Get, "/min-amount?#{{ currency_from: coin, currency_to: coin, fiat_equivalent: "usd" }.to_query}")["fiat_equivalent"]

  private

  def request(klass, path, params = nil)
    req = klass.new("/v1#{path}", "x-api-key" => @key, "Content-Type" => "application/json", "User-Agent" => "RisingSites/1.0")
    req.body = JSON.generate(params) if params
    res = Net::HTTP.start(@host, 443, use_ssl: true, open_timeout: 10, read_timeout: 30) { |http| http.request(req) }
    data = JSON.parse(res.body.presence || "{}")
    raise Error, "NOWPayments #{res.code}: #{data["message"] if data.is_a?(Hash)}" unless res.is_a?(Net::HTTPSuccess) && data.is_a?(Hash)
    data
  rescue JSON::ParserError
    raise Error, "NOWPayments #{res.code}: unexpected response"
  rescue *NET_ERRORS => e
    raise Error, "连接 NOWPayments 失败（#{e.class}）"
  end
end
