# Requests reach the app through Cloudflare, then Traefik. Without this, request.remote_ip
# was a Cloudflare edge address, so every per-visitor limit (rate limits, CSV, sign-in) was
# shared by everyone behind the same edge. Trusting Cloudflare's published ranges (plus the
# private ones Rails trusts already) makes remote_ip the visitor's own address. A request
# that skips Cloudflare and hits the server directly still gets its real address: a forged
# X-Forwarded-For from an untrusted address is ignored.
# Ranges: https://www.cloudflare.com/ips/
CLOUDFLARE_RANGES = %w[
  173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22 141.101.64.0/18 108.162.192.0/18
  190.93.240.0/20 188.114.96.0/20 197.234.240.0/22 198.41.128.0/17 162.158.0.0/15 104.16.0.0/13
  104.24.0.0/14 172.64.0.0/13 131.0.72.0/22
  2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32 2405:8100::/32 2a06:98c0::/29 2c0f:f248::/32
].map { |r| IPAddr.new(r) }.freeze

Rails.application.config.action_dispatch.trusted_proxies =
  ActionDispatch::RemoteIp::TRUSTED_PROXIES + CLOUDFLARE_RANGES

# Traefik may replace X-Forwarded-For with the Cloudflare edge address it saw. When the
# address Rails worked out is a Cloudflare edge, the visitor is in CF-Connecting-IP, a header
# Cloudflare sets and Traefik leaves alone. A request that doesn't come from Cloudflare can't
# use it: its address isn't in the Cloudflare ranges, so the header is ignored.
class CloudflareClientIp
  def initialize(app) = @app = app

  def call(env)
    cf = env["HTTP_CF_CONNECTING_IP"]
    if cf && (ip = env["action_dispatch.remote_ip"]) && self.class.cloudflare?(ip.to_s)
      visitor = (IPAddr.new(cf.strip).to_s rescue nil)
      env["action_dispatch.remote_ip"] = visitor if visitor
    end
    @app.call(env)
  end

  def self.cloudflare?(ip)
    addr = IPAddr.new(ip)
    CLOUDFLARE_RANGES.any? { |r| r.include?(addr) }
  rescue IPAddr::InvalidAddressError
    false
  end
end

Rails.application.config.middleware.insert_after ActionDispatch::RemoteIp, CloudflareClientIp
