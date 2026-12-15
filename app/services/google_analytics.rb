require "net/http"

# Reads visitor numbers from the GA4 Data API with a service-account key that is
# stored (encrypted) in the admin. Setup: create a service account in Google Cloud,
# enable the "Google Analytics Data API", add the account's e-mail as a Viewer of the
# GA4 property, then paste the JSON key and the numeric property ID in the admin.
class GoogleAnalytics
  Error = Class.new(StandardError)
  TOKEN_URL = URI("https://oauth2.googleapis.com/token")
  API = "https://analyticsdata.googleapis.com/v1beta/properties"
  SCOPE = "https://www.googleapis.com/auth/analytics.readonly"
  RANGES = { "7" => "7daysAgo", "28" => "28daysAgo", "90" => "90daysAgo" }.freeze

  def self.configured? = Setting.get("analytics.ga_property_id").present? && Setting.get("analytics.ga_credentials").present?

  def self.report(days: "28", refresh: false)
    days = RANGES.key?(days.to_s) ? days.to_s : "28"
    key = [ "ga-report", days, Setting.get("analytics.ga_property_id"), Setting.find_by(key: "analytics.ga_credentials")&.updated_at.to_i ]
    Rails.cache.delete(key) if refresh
    Rails.cache.fetch(key, expires_in: 15.minutes) { new.report(days) }
  end

  def initialize(property_id: Setting.get("analytics.ga_property_id"), credentials: Setting.get("analytics.ga_credentials"))
    raise Error, "Google Analytics is not configured" if property_id.blank? || credentials.blank?
    @property = property_id.to_s.delete_prefix("properties/").strip
    @credentials = credentials.is_a?(Hash) ? credentials : JSON.parse(credentials)
  rescue JSON::ParserError
    raise Error, "The service account key is not valid JSON"
  end

  def report(days)
    range = [ { startDate: RANGES.fetch(days), endDate: "today" } ]
    metrics = %w[activeUsers newUsers sessions screenPageViews averageSessionDuration bounceRate]
    batch = post("#{API}/#{@property}:batchRunReports", requests: [
      { dateRanges: range, metrics: metrics.map { |m| { name: m } } },
      { dateRanges: range, dimensions: [ { name: "date" } ], metrics: %w[activeUsers sessions screenPageViews].map { |m| { name: m } },
        orderBys: [ { dimension: { dimensionName: "date" } } ], limit: 100 },
      { dateRanges: range, dimensions: [ { name: "pagePath" } ], metrics: %w[screenPageViews activeUsers].map { |m| { name: m } },
        orderBys: [ { metric: { metricName: "screenPageViews" }, desc: true } ], limit: 20 },
      { dateRanges: range, dimensions: [ { name: "country" } ], metrics: [ { name: "activeUsers" } ],
        orderBys: [ { metric: { metricName: "activeUsers" }, desc: true } ], limit: 15 },
      { dateRanges: range, dimensions: [ { name: "sessionDefaultChannelGroup" } ], metrics: [ { name: "sessions" } ],
        orderBys: [ { metric: { metricName: "sessions" }, desc: true } ], limit: 10 }
    ])
    totals, daily, pages, countries, channels = batch.fetch("reports", []).map { |r| self.class.rows(r) }
    realtime = begin
      self.class.rows(post("#{API}/#{@property}:runRealtimeReport", metrics: [ { name: "activeUsers" } ])).first&.dig("activeUsers")
    rescue Error
      nil
    end
    { "days" => days, "fetched_at" => Time.current.iso8601, "realtime" => realtime,
      "totals" => totals&.first || {}, "daily" => daily || [], "pages" => pages || [],
      "countries" => countries || [], "channels" => channels || [] }
  end

  # Turns a GA4 report into [{ "dimension" => value, "metric" => number }].
  def self.rows(report)
    dims = Array(report["dimensionHeaders"]).map { |h| h["name"] }
    mets = Array(report["metricHeaders"]).map { |h| h["name"] }
    Array(report["rows"]).map do |row|
      d = dims.zip(Array(row["dimensionValues"]).map { |v| v["value"] }).to_h
      m = mets.zip(Array(row["metricValues"]).map { |v| v["value"].to_s.include?(".") ? v["value"].to_f.round(2) : v["value"].to_i }).to_h
      d.merge(m)
    end
  end

  # Signed JWT for the OAuth 2.0 service-account flow.
  def self.jwt(credentials, now = Time.now.to_i)
    enc = ->(h) { Base64.urlsafe_encode64(h.to_json, padding: false) }
    unsigned = "#{enc.({ alg: 'RS256', typ: 'JWT' })}.#{enc.({ iss: credentials['client_email'], scope: SCOPE, aud: TOKEN_URL.to_s, iat: now, exp: now + 3600 })}"
    key = OpenSSL::PKey::RSA.new(credentials["private_key"].to_s)
    "#{unsigned}.#{Base64.urlsafe_encode64(key.sign(OpenSSL::Digest.new('SHA256'), unsigned), padding: false)}"
  rescue OpenSSL::PKey::PKeyError
    raise Error, "The service account key has no valid private_key"
  end

  private

  def token
    @token ||= begin
      res = Net::HTTP.post_form(TOKEN_URL, grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: self.class.jwt(@credentials))
      data = JSON.parse(res.body) rescue {}
      raise Error, "Google sign-in failed: #{data['error_description'] || data['error'] || res.code}" unless res.is_a?(Net::HTTPSuccess)
      data["access_token"]
    end
  end

  def post(url, body)
    uri = URI(url)
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) do |http|
      http.post(uri.path, body.to_json, "Authorization" => "Bearer #{token}", "Content-Type" => "application/json")
    end
    data = JSON.parse(res.body) rescue {}
    raise Error, "Google Analytics: #{data.dig('error', 'message') || res.code}" unless res.is_a?(Net::HTTPSuccess)
    data
  end
end
