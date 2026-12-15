require "net/http"
require "json"

# Checks whether a name is registered under many TLDs using the registries'
# own RDAP servers (found through the IANA bootstrap file). For registered
# names it also reads the registration date, expiry date and registrar.
class TldCheck
  GROUPS = {
    popular: %w[com net org co],
    tech: %w[io ai app dev tech],
    short: %w[me sh xyz cc tv to site online]
  }.freeze
  TLDS = GROUPS.values.flatten.freeze
  VARIANTS = ["get%s", "try%s", "%sapp", "%shq", "use%s"].freeze

  BOOTSTRAP_URL = "https://data.iana.org/rdap/dns.json".freeze
  # Country-code TLDs are missing from the IANA bootstrap file.
  FALLBACK_SERVERS = {
    "io" => "https://rdap.identitydigital.services/rdap/",
    "me" => "https://rdap.identitydigital.services/rdap/",
    "sh" => "https://rdap.identitydigital.services/rdap/",
    "co" => "https://rdap.registry.co/co/"
  }.freeze

  Result = Struct.new(:domain, :tld, :status, :registered_on, :expires_on, :registrar, keyword_init: true) do
    def taken? = status == :taken
    def free? = status == :free
  end

  def self.normalize(name)
    name.to_s.downcase.strip.sub(%r{\Ahttps?://}, "").sub(/\Awww\./, "").split(/[\/.]/).first.to_s.gsub(/[^a-z0-9-]/, "").gsub(/\A-+|-+\z/, "")[0, 63]
  end

  def initialize(name)
    @name = self.class.normalize(name)
  end

  attr_reader :name

  def results
    return [] if @name.blank?
    check_all(TLDS.map { |tld| "#{@name}.#{tld}" })
  end

  # The same name with common prefixes and suffixes, under .com only.
  def variants
    return [] if @name.blank?
    names = VARIANTS.map { |v| format(v, @name) }.select { |n| n.size <= 63 }
    check_all(names.map { |n| "#{n}.com" })
  end

  private

  def check_all(domains)
    servers # load the bootstrap once before the lookups run in parallel
    domains.map { |d| Thread.new { check(d) } }.map(&:value)
  end

  def check(domain)
    tld = domain.split(".").last
    key = "tld:v2:#{domain}"
    result = Rails.cache.read(key) || lookup(domain, tld)
    Rails.cache.write(key, result, expires_in: 6.hours) unless result.status == :unknown
    result
  end

  def lookup(domain, tld, attempt: 1)
    base = servers[tld]
    return Result.new(domain: domain, tld: tld, status: :unknown) unless base
    uri = URI.join(base.end_with?("/") ? base : "#{base}/", "domain/#{domain}")
    code = body = nil
    begin
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 4, read_timeout: 6) do |http|
        http.request(Net::HTTP::Get.new(uri.request_uri, "Accept" => "application/rdap+json")) do |res|
          code = res.code.to_i
          body = res.body if code == 200
        end
      end
    rescue OpenSSL::SSL::SSLError
      # Some registries close the connection without a TLS close_notify after
      # sending the response; the status code we already read is still valid.
      raise if code.nil?
    end
    case code
    when 200 then parse_taken(domain, tld, body)
    when 404 then Result.new(domain: domain, tld: tld, status: :free)
    else
      # Registries sometimes rate-limit parallel lookups; try once more.
      return lookup(domain, tld, attempt: 2) if attempt < 2 && sleep(0.6)
      Result.new(domain: domain, tld: tld, status: :unknown)
    end
  rescue StandardError
    Result.new(domain: domain, tld: tld, status: :unknown)
  end

  def parse_taken(domain, tld, body)
    data = body.present? ? JSON.parse(body) : {}
    events = Array(data["events"]).to_h { |e| [e["eventAction"], e["eventDate"]] }
    registrar = Array(data["entities"]).find { |e| Array(e["roles"]).include?("registrar") }
    name = registrar && Array(registrar.dig("vcardArray", 1)).find { |f| f[0] == "fn" }&.last
    Result.new(domain: domain, tld: tld, status: :taken,
               registered_on: date(events["registration"]), expires_on: date(events["expiration"]),
               registrar: name.presence)
  rescue JSON::ParserError
    Result.new(domain: domain, tld: tld, status: :taken)
  end

  def date(str) = (Date.parse(str) if str.present?) rescue nil

  def servers
    @servers ||= Rails.cache.fetch("rdap:bootstrap", expires_in: 1.day) do
      data = JSON.parse(Net::HTTP.get(URI(BOOTSTRAP_URL)))
      data["services"].each_with_object(FALLBACK_SERVERS.dup) do |(tlds, urls), map|
        url = urls.find { |u| u.start_with?("https") } || urls.first
        tlds.each { |t| map[t] ||= url }
      end
    rescue StandardError
      nil
    end || FALLBACK_SERVERS
  end
end
