# Keeps scrapers from copying the rankings page by page, while people and search engines
# browse as before.
#   1. Scraping tools and data-harvesting crawlers (by User-Agent) get 403.
#   2. Each visitor (by IP) may open PER_MINUTE pages a minute and PER_HOUR an hour; search
#      engines, which can't be told apart from a fake cheaply, get a larger allowance.
#      Over the limit: the "too many requests" page. Far over the hourly limit: blocked BAN.
#   3. A hidden link (TRAP_PATH, disallowed in robots.txt) that only bots follow: opening it
#      blocks that IP for BAN.
# Requests from private addresses (health checks, the post-deploy warm-up) are never limited.
module BotGuard
  extend ActiveSupport::Concern

  PER_MINUTE = 60
  PER_HOUR = 1_200
  BOT_PER_MINUTE = 300
  BAN_AFTER_HOUR = PER_HOUR * 2
  BAN = 24.hours
  TRAP_PATH = "/data/all-sites"

  BAD_AGENTS = /
    python-requests|python-urllib|python-httpx|aiohttp|httpx|scrapy|pyspider|mechanize|
    go-http-client|okhttp|java\/|apache-httpclient|libwww-perl|lwp::|wget|curl\/|node-fetch|axios|undici|
    got\s\(|guzzle|php\/|ruby|headlesschrome|phantomjs|selenium|puppeteer|playwright|
    ahrefsbot|semrushbot|mj12bot|dotbot|petalbot|bytespider|dataforseobot|blexbot|serpstatbot|
    barkrowler|megaindex|seekport|zoominfobot|gptbot|ccbot|claudebot|anthropic-ai|cohere-ai|
    diffbot|omgili|imagesiftbot|timpibot|friendlycrawler
  /xi
  GOOD_BOTS = /googlebot|google-inspectiontool|bingbot|baiduspider|yandex|duckduckbot|applebot|sogou|
    360spider|yeti|naverbot|facebookexternalhit|twitterbot|slackbot|telegrambot|discordbot|linkedinbot|
    whatsapp/xi

  included do
    before_action :guard_against_bots
  end

  class_methods do
    def private_ip?(ip)
      addr = IPAddr.new(ip.to_s)
      addr.private? || addr.loopback? || addr.link_local?
    rescue IPAddr::InvalidAddressError
      false
    end
  end

  private

  def guard_against_bots
    ip = request.remote_ip
    return if self.class.private_ip?(ip)
    agent = request.user_agent.to_s
    return head(:forbidden) if Rails.cache.read(["ban", ip])
    return ban!(ip) if request.path == TRAP_PATH
    return head(:forbidden) if agent.strip.empty? || agent.match?(BAD_AGENTS)

    good_bot = agent.match?(GOOD_BOTS)
    minute = count(["hits-m", ip, Time.current.to_i / 60], 2.minutes)
    hour = count(["hits-h", ip, Time.current.to_i / 3600], 2.hours)
    return ban!(ip) if hour > (good_bot ? BAN_AFTER_HOUR * 5 : BAN_AFTER_HOUR)
    too_many_requests if minute > (good_bot ? BOT_PER_MINUTE : PER_MINUTE) || (!good_bot && hour > PER_HOUR)
  end

  def count(key, ttl) = Rails.cache.increment(key, 1, expires_in: ttl) || 1

  def ban!(ip)
    Rails.cache.write(["ban", ip], true, expires_in: BAN)
    Rails.logger.warn("[bot-guard] blocked #{ip} for #{BAN.inspect} (#{request.path}, #{request.user_agent.to_s.first(120)})")
    head :forbidden
  end
end
