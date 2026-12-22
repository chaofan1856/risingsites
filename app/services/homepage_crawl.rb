# Reads one site's public homepage, politely, and works out what the site is.
#
#   HomepageCrawl.new("example.com").call  # => Result
#
# - robots.txt is read first; if it shuts RisingSitesBot (or every bot) out of "/", the
#   homepage is not fetched.
# - Only the homepage is read, capped at 1.5 MB. Nothing but the fields below is kept.
# - A domain whose homepage doesn't answer, isn't HTML, or forwards to a different site
#   (CDNs, APIs, ad and DNS hosts, aliases) is not listed.
require "net/http"
require "ipaddr"
require "socket"
require "zlib"

class HomepageCrawl
  USER_AGENT = "Mozilla/5.0 (compatible; RisingSitesBot/1.0; +https://risingsites.com/about)".freeze
  MAX_BYTES = 1_500_000

  Result = Struct.new(:status, :listed, :name, :description, :lang, :country, :category, :providers, :adult, :spam, keyword_init: true)

  # Country-code TLDs sold as generic names; they say nothing about where a site is from.
  GENERIC_CC = %w[io ai co tv me ly to gg fm sh cc ws la so im ac nu tk ml ga cf gq pw vc ag gd sc mu st cx bz].freeze
  # Language with no region => the country it most likely means.
  LANG_COUNTRY = {
    "ja" => "JP", "ko" => "KR", "zh" => "CN", "ru" => "RU", "de" => "DE", "fr" => "FR", "it" => "IT", "pl" => "PL",
    "tr" => "TR", "vi" => "VN", "id" => "ID", "th" => "TH", "fa" => "IR", "uk" => "UA", "nl" => "NL", "cs" => "CZ",
    "he" => "IL", "pt" => "BR", "es" => "ES", "sv" => "SE", "da" => "DK", "fi" => "FI", "no" => "NO", "nb" => "NO",
    "el" => "GR", "hu" => "HU", "ro" => "RO", "bg" => "BG", "sk" => "SK", "hr" => "HR", "sr" => "RS", "lt" => "LT",
    "lv" => "LV", "et" => "EE", "bn" => "BD", "hi" => "IN", "ur" => "PK", "ms" => "MY", "ar" => "SA", "kk" => "KZ",
    "uz" => "UZ", "az" => "AZ", "ka" => "GE", "hy" => "AM", "sl" => "SI", "en" => "US"
  }.freeze
  ADULT_WORDS = /porn|xxx|hentai|bold ?web ?series|\bjav\b|\Ajav\d|\b\d+av\b|onlyfans|\bleaked\b|\bleaks?\b.*\bvideos\b|成人|av女優|アダルト|야동|성인|\bescorts?\b(?!\s+(carriers?|ships?|vessels?|destroyers?|missions?|duty|fighters?))|blocked due to legislation|\bnsfw\b|sex ?(cams?|videos?|chat)|色情|порно/
  # Descriptions are longer and wordier, so only unmistakable terms count there ("leaked"
  # alone would catch news sites). "Jav…" is often a cut-off "JavaScript".
  ADULT_DESCRIPTION_WORDS = /porn|hentai|\bxxx\s+(videos?|movies?|tube|porn|sex)|\bfree\s+xxx\b|sex\s?(videos?|stories|story|cams?|chat|tube)|\badult\s+(videos?|games?|films?|movies?|content|sites?|humor)|\berotica?\b|\bnsfw\b|\bescorts?\b(?!\s+(carriers?|ships?|vessels?|destroyers?|missions?|duty|fighters?))|\bbokep\b|\bjav\b(?![.…a-z])|camrips?|\bmms\b.*\b(desi|leaked)|desi\s+(sex|mms)|色情|成人(影片|视频|視頻|网站|網站|内容|內容)|日本AV|国产AV|國產AV|порно|хентай|секс|야동|アダルト|エロ/i

  def self.adult_text?(name, domain, description)
    "#{name} #{domain}".downcase.match?(ADULT_WORDS) || "#{name} #{description}".match?(ADULT_DESCRIPTION_WORDS)
  end

  attr_reader :html, :address, :robots # after call: the homepage as read, where it was, robots.txt

  # Another page of the same site, if its robots.txt lets us; nil otherwise.
  def read(url)
    uri = URI(url)
    return unless same_site?(uri.host) && path_allowed?(uri.path.presence || "/")
    page = fetch(uri)
    page[:body] if page && page[:html] && !page[:blocked] && same_site?(page[:host])
  rescue URI::InvalidURIError
    nil
  end

  # The same, with how it went: { code:, seconds:, address:, html:, body: }. nil when it isn't
  # allowed, leaves the site or doesn't answer.
  def visit(url)
    uri = URI(url)
    began = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    4.times do
      return unless own?(uri.host) && path_allowed?(uri.path.presence || "/")
      res = get(uri, max: MAX_BYTES) or return
      if res.is_a?(Net::HTTPRedirection)
        uri = URI.join(uri.to_s, res["location"].to_s)
        next
      end
      type = res["content-type"].to_s
      return { code: res.code.to_i, seconds: Process.clock_gettime(Process::CLOCK_MONOTONIC) - began, address: uri.to_s,
               html: type.blank? || type.include?("html"), body: res.is_a?(Net::HTTPSuccess) ? to_utf8(res.body.to_s, type) : "" }
    end
    nil
  rescue URI::Error
    nil
  end

  # A sitemap file, unpacked; nil when it is missing or longer than max.
  def file(url, max:)
    uri = URI(url)
    4.times do
      return unless uri.is_a?(URI::HTTP) && own?(uri.host)
      res = get(uri, max: max) or return
      if res.is_a?(Net::HTTPRedirection)
        uri = URI.join(uri.to_s, res["location"].to_s)
        next
      end
      return unless res.is_a?(Net::HTTPSuccess)
      body = res.body.to_s
      body = Zlib::GzipReader.new(StringIO.new(body)).read(max + 1).to_s if body.byteslice(0, 2) == "\x1F\x8B".b
      return (body.dup.force_encoding("UTF-8").scrub("") if body.bytesize <= max)
    end
    nil
  rescue URI::Error, Zlib::Error
    nil
  end

  def own?(host) = same_site?(host)

  # Whether robots.txt shuts this reader out of the whole site.
  def closed_to?(agent) = home_closed?(rules_for(agent))

  # public_only: refuse addresses inside our own network (for domains a visitor picked).
  def initialize(domain, public_only: false)
    @domain = domain.to_s.downcase
    @public_only = public_only
  end

  def call
    return Result.new(status: :blocked, listed: true, providers: []) if robots_blocks_home?

    page = fetch(URI("https://#{@domain}/")) || fetch(URI("https://www.#{@domain}/")) || fetch(URI("http://#{@domain}/"))
    return Result.new(status: :unreachable, listed: false, providers: []) unless page
    return Result.new(status: :not_html, listed: false, providers: []) unless page[:html]
    # A web page that turns bots away (a Cloudflare check, a 403 page) still means a real website.
    return Result.new(status: :blocked, listed: same_site?(page[:host]), providers: []) if page[:blocked]

    html = @html = page[:body]
    @address = page[:address]
    head = html
    title = clean(head[%r{<title[^>]*>(.*?)</title>}im, 1])
    site_name = meta(head, "og:site_name")
    name = pick_name(site_name, title)
    description = meta(head, "description") || meta(head, "og:description") || meta(head, "twitter:description") ||
                  json_ld_description(html) || first_sentence(html, name)
    lang = head[/<html[^>]*\blang\s*=\s*["']?([a-zA-Z]{2,3}(?:[-_][a-zA-Z0-9]{2,4})?)/i, 1]&.downcase&.tr("_", "-")
    text = [title, site_name, description, @domain].compact.join(" ").downcase
    adult = head.match?(/RTA-5042-1996-1400-1577-RTA|<meta[^>]+name=["']rating["'][^>]+content=["'](adult|mature|RTA)/i) || self.class.adult_text?(title, @domain, description)

    Result.new(
      status: :ok,
      listed: same_site?(page[:host]) && !SiteClassifier.placeholder?(title, description),
      name: name,
      description: description&.truncate(200, separator: " "),
      lang: lang,
      country: country_for(lang),
      category: SiteClassifier.category(@domain, text),
      providers: PaymentScan::SIGNATURES.select { |_, sigs| sigs.any? { |s| html.downcase.include?(s) } }.keys,
      adult: adult,
      spam: SiteClassifier.gambling?(@domain, text)
    )
  end

  private

  def robots_blocks_home?
    res = get(URI("https://#{@domain}/robots.txt"), max: 200_000)
    @robots = res.is_a?(Net::HTTPSuccess) ? to_utf8(res.body.to_s, "") : ""
    closed_to?("risingsitesbot")
  rescue StandardError
    false
  end

  # The robots.txt rules for one reader: its own group, else the one for everybody.
  def rules_for(agent)
    groups = []
    current = nil
    @robots.to_s.each_line do |line|
      key, value = line.sub(/#.*/, "").split(":", 2).map { |s| s.to_s.strip }
      next if key.blank?
      case key.downcase
      when "user-agent"
        current = { agents: [], rules: [] } if current.nil? || current[:rules].any?
        groups << current unless groups.include?(current)
        current[:agents] << value.downcase
      when "allow", "disallow"
        current[:rules] << [key.downcase, value] if current
      end
    end
    group = groups.find { |g| g[:agents].any? { |a| a.include?(agent) } } || groups.find { |g| g[:agents].include?("*") }
    group ? group[:rules] : []
  end

  # The longest rule that fits decides; on a tie, "allow" wins.
  def path_allowed?(path)
    fits = rules_for("risingsitesbot").select { |_, v| v.present? && path.match?(/\A#{Regexp.escape(v).gsub("\\*", ".*").sub(/\\\$\z/, "\\z")}/) }
    best = fits.max_by { |k, v| [ v.size, k == "allow" ? 1 : 0 ] }
    best.nil? || best.first == "allow"
  end

  def home_closed?(rules)
    rules.any? { |k, v| k == "disallow" && %w[/ /*].include?(v) } && rules.none? { |k, v| k == "allow" && %w[/ /$].include?(v) }
  end

  def fetch(uri, hops = 0)
    return if hops > 5
    res = get(uri, max: MAX_BYTES) or return
    case res
    when Net::HTTPRedirection
      fetch(URI.join(uri.to_s, res["location"].to_s), hops + 1)
    when Net::HTTPSuccess
      type = res["content-type"].to_s
      body = to_utf8(res.body.to_s, type)
      # A tiny page that only forwards (meta refresh or a script setting location) counts as a redirect.
      if body.size < 5_000 && (to = soft_redirect(body)) && (next_uri = (URI.join(uri.to_s, to) rescue nil)) &&
         next_uri.is_a?(URI::HTTP) && same_site?(next_uri.host) && next_uri.to_s != uri.to_s
        return fetch(next_uri, hops + 1)
      end
      { host: uri.host, address: uri.to_s, html: type.blank? || type.include?("html"), body: body }
    when Net::HTTPForbidden, Net::HTTPUnauthorized, Net::HTTPTooManyRequests, Net::HTTPServiceUnavailable
      { host: uri.host, html: true, blocked: true, body: "" } if res["content-type"].to_s.include?("html")
    end
  rescue StandardError
    nil
  end

  def get(uri, max:)
    return if @public_only && !public_host?(uri.host)
    Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 4, read_timeout: 6, ssl_timeout: 4) do |http|
      req = Net::HTTP::Get.new(uri.request_uri.presence || "/", "User-Agent" => USER_AGENT, "Accept" => "text/html,*/*;q=0.5",
                                                                "Accept-Language" => "en;q=0.8,*;q=0.5")
      http.request(req) do |res|
        if res.is_a?(Net::HTTPSuccess)
          body = +""
          res.read_body { |chunk| body << chunk; break if body.bytesize > max }
          res.instance_variable_set(:@body, body)
          res.instance_variable_set(:@read, true)
        end
        return res
      end
    end
  rescue StandardError
    nil
  end

  def public_host?(host)
    ips = Addrinfo.getaddrinfo(host, nil, nil, :STREAM).map { |a| IPAddr.new(a.ip_address.sub(/%.*/, "")) }
    ips.any? && ips.none? { |ip| ip.private? || ip.loopback? || ip.link_local? || ip.to_i.zero? }
  rescue SocketError, IPAddr::Error
    false
  end

  def to_utf8(body, type)
    charset = type[/charset=["']?([\w-]+)/i, 1] || body[0, 4000][/<meta[^>]+charset=["']?([\w-]+)/i, 1]
    enc = Encoding.find(charset.to_s) rescue Encoding::UTF_8
    s = body.dup.force_encoding(enc)
    s = s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "") unless enc == Encoding::UTF_8
    s.force_encoding("UTF-8").scrub("")
  rescue StandardError
    body.dup.force_encoding("UTF-8").scrub("")
  end

  def soft_redirect(body)
    body[/<meta[^>]+http-equiv\s*=\s*["']?refresh["']?[^>]*content\s*=\s*["'][^"']*url\s*=\s*['"]?([^"'>\s]+)/i, 1] ||
      body[/(?:window\.|document\.)?location(?:\.href)?\s*=\s*["']([^"']+)["']/, 1] ||
      body[/location\.replace\(\s*["']([^"']+)["']/, 1]
  end

  # schema.org description in a JSON-LD block (WebSite, Organization…).
  def json_ld_description(html)
    html.scan(%r{<script[^>]+application/ld\+json[^>]*>(.*?)</script>}im).each do |(json)|
      text = json[/"description"\s*:\s*"((?:[^"\\]|\\.){20,400})"/, 1] or next
      text = (JSON.parse(%("#{text}")) rescue text)
      return clean(text) if text.present?
    end
    nil
  end

  # Last resort: the first paragraph that reads like a sentence and names the site itself
  # (so not a news teaser, a menu, a cookie notice or a script warning).
  NOT_ABOUT = /\A(home|menu|skip|search|log ?in|sign (in|up)|cookie|©|copyright)\b|cookies?\b|javascript|enable js|browser|\bclick here\b/i

  def first_sentence(html, name)
    names = [name.to_s.downcase.strip, @domain.split(".").first].reject { |n| n.size < 3 }
    return if names.empty?
    body = html.sub(%r{.*?<body[^>]*>}im, "").gsub(%r{<(script|style|nav|header|footer|noscript)\b.*?</\1>}im, " ")
    body.scan(%r{<p[^>]*>(.*?)</p>}im).first(15).each do |(p)|
      text = clean(p) or next
      next if text.size < 50 || text.size > 400 || text.match?(NOT_ABOUT) || !text[0, 220].match?(/[.!?。！？](\s|\z)/)
      next unless names.any? { |n| text.downcase.include?(n) }
      next if text.match?(/\A[A-Z][A-Z .,]{2,40}\s+[—–-]\s/) # a news dateline
      next if text.split.size >= 6 && text.split.count { |w| w.match?(/\A[A-Z][a-z]*\z/) } > text.split.size * 0.6 # a row of menu words
      return text
    end
    nil
  end

  def meta(head, name)
    tag = head[/<meta\b[^>]*(?:name|property)\s*=\s*["']#{Regexp.escape(name)}["'][^>]*>/i] or return
    clean(tag[/content\s*=\s*"([^"]*)"/i, 1] || tag[/content\s*=\s*'([^']*)'/i, 1])
  end

  def clean(s)
    return if s.nil?
    v = Nokogiri::HTML5.fragment(s.gsub(/<[^>]+>/, " ")).text.gsub(/[[:space:]\u200b\ufeff]+/, " ").strip # decodes every entity (&eacute; …); &nbsp; counts as a space
    v.presence
  end

  # The forwarded-to host must still be this domain (or one of its subdomains).
  def same_site?(host)
    h = host.to_s.downcase.delete_prefix("www.")
    h == @domain || h.end_with?(".#{@domain}") || @domain.end_with?(".#{h}")
  end

  # og:site_name, else the part of the title that names the site.
  def pick_name(site_name, title)
    return site_name.truncate(60) if site_name && site_name.size <= 60
    return if title.blank?
    parts = title.split(/\s+[|·•–—:-]\s+|\s*[|｜]\s*/).map(&:strip).reject(&:blank?)
    label = @domain.split(".").first
    (parts.find { |p| p.downcase.delete(" ").include?(label) } || parts.first || title).truncate(60)
  end

  def country_for(lang)
    tld = @domain.split(".").last
    return "GB" if tld == "uk"
    return tld.upcase if tld.size == 2 && !GENERIC_CC.include?(tld) && tld != "eu"
    return unless lang
    base, region = lang.split("-", 2)
    return region.upcase if region&.match?(/\A[a-z]{2}\z/i)
    LANG_COUNTRY[base]
  end
end
