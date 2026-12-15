# Reads a site's public homepage once and lists the payment services its HTML loads.
# Only the homepage is fetched; nothing is stored except the provider names.
require "net/http"

class PaymentScan
  SIGNATURES = {
    "Stripe" => %w[js.stripe.com checkout.stripe.com buy.stripe.com billing.stripe.com],
    "PayPal" => %w[paypal.com/sdk/js paypalobjects.com/api www.paypalobjects.com/js],
    "Paddle" => %w[cdn.paddle.com paddle.js],
    "Lemon Squeezy" => %w[lemonsqueezy.com/js app.lemonsqueezy.com],
    "Gumroad" => %w[gumroad.com/js],
    "Braintree" => %w[js.braintreegateway.com braintree-api.com],
    "Adyen" => %w[checkoutshopper-live.adyen.com checkoutshopper-live-us.adyen.com],
    "Klarna" => %w[js.klarna.com x.klarnacdn.net klarnaservices.com],
    "Razorpay" => %w[checkout.razorpay.com],
    "Chargebee" => %w[js.chargebee.com]
  }.freeze
  PROVIDERS = SIGNATURES.keys.freeze
  USER_AGENT = "Mozilla/5.0 (compatible; RisingSitesBot/1.0; homepage payment check)".freeze
  MAX_BYTES = 3_000_000

  Result = Struct.new(:providers, :status, keyword_init: true)

  def initialize(domain) = @domain = domain

  def call
    html = fetch(URI("https://#{@domain}/")) or return Result.new(providers: [], status: :unreachable)
    text = html.downcase
    Result.new(providers: SIGNATURES.select { |_, sigs| sigs.any? { |s| text.include?(s) } }.keys, status: :ok)
  end

  private

  def fetch(uri, hops = 0)
    return if hops > 4
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 6, read_timeout: 10) do |http|
      req = Net::HTTP::Get.new(uri.request_uri.presence || "/", "User-Agent" => USER_AGENT, "Accept" => "text/html")
      http.request(req) do |res|
        case res
        when Net::HTTPRedirection
          return fetch(URI.join(uri.to_s, res["location"].to_s), hops + 1)
        when Net::HTTPSuccess
          body = +""
          res.read_body { |chunk| body << chunk; break if body.bytesize > MAX_BYTES }
          return body.force_encoding("UTF-8").scrub
        else
          return nil
        end
      end
    end
  rescue StandardError
    nil
  end
end
