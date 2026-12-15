require "net/http"

# "Sign in with Google" (OpenID Connect, authorization code flow) without a gem.
# The ID token comes straight from Google's token endpoint over HTTPS, so its claims can be
# read without checking the signature (Google's own guidance); we still check who issued it,
# for whom, when it expires, the nonce, and that the email is verified.
module GoogleAuth
  AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth".freeze
  TOKEN_URL = URI("https://oauth2.googleapis.com/token").freeze
  ISSUERS = %w[accounts.google.com https://accounts.google.com].freeze
  class Error < StandardError; end

  module_function

  def client_id = Setting.get("login.google_client_id").presence
  def client_secret = Setting.get("login.google_client_secret").presence
  def ready? = client_id.present? && client_secret.present?

  def authorize_url(redirect_uri:, state:, nonce:, locale: nil)
    query = { client_id: client_id, redirect_uri: redirect_uri, response_type: "code", scope: "openid email profile",
              state: state, nonce: nonce, prompt: "select_account", hl: locale }.compact
    "#{AUTH_URL}?#{URI.encode_www_form(query)}"
  end

  # Swaps the code for the signed-in person's claims (sub, email, name, picture).
  def claims(code:, redirect_uri:, nonce:)
    res = Net::HTTP.post_form(TOKEN_URL, code: code.to_s, client_id: client_id, client_secret: client_secret,
                                         redirect_uri: redirect_uri, grant_type: "authorization_code")
    body = JSON.parse(res.body) rescue {}
    raise Error, "token #{res.code}: #{body["error"]}" unless res.is_a?(Net::HTTPSuccess) && body["id_token"]
    c = decode(body["id_token"])
    raise Error, "wrong issuer" unless ISSUERS.include?(c["iss"])
    raise Error, "wrong audience" unless c["aud"] == client_id
    raise Error, "expired" unless c["exp"].to_i > Time.current.to_i
    raise Error, "nonce" unless c["nonce"].present? && ActiveSupport::SecurityUtils.secure_compare(c["nonce"], nonce.to_s)
    raise Error, "email not verified" unless c["email_verified"] == true || c["email_verified"] == "true"
    c
  rescue SocketError, Timeout::Error, SystemCallError, OpenSSL::SSL::SSLError => e
    raise Error, e.message
  end

  def decode(jwt)
    payload = jwt.to_s.split(".")[1] or raise Error, "bad token"
    JSON.parse(Base64.urlsafe_decode64(payload + "=" * (-payload.size % 4)))
  rescue JSON::ParserError, ArgumentError
    raise Error, "bad token"
  end
end
