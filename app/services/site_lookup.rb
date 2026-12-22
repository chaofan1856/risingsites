# Looks up any domain on demand, the first time someone opens its page.
#
#   SiteLookup.find_or_create("example.com", ip: request.remote_ip)  # => Site or nil
#   SiteLookup.refresh(site)  # homepage + registration date, in parallel, within a few seconds
#
# A domain outside the ranked lists is added only if it resolves in DNS, and each visitor
# can add a limited number per hour. Such sites have no rank: their page says the traffic
# is below what the public lists can measure.
require "resolv"

module SiteLookup
  DOMAIN = /\A(?=.{4,253}\z)([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}\z/
  PER_HOUR = 30
  CRAWL_SECONDS = 9
  RDAP_SECONDS = 5
  RECHECK_AFTER = 1.hour # how soon a visitor may ask for a site to be checked again
  STALE_AFTER = 30.days  # details older than this are read again when someone opens the page

  module_function

  def valid?(domain) = domain.to_s.match?(DOMAIN)

  def find_or_create(domain, ip:)
    site = Site.find_by(domain: domain)
    return site if site
    return unless valid?(domain) && allowed?(ip) && resolves?(domain)
    Site.create_or_find_by!(domain: domain) do |s|
      s.tld = domain.split(".").last
      s.category = "other"
      s.listed = false
    end
  end

  # Fills in a site nobody has crawled yet. Returns quickly even if the site is slow.
  def refresh(site)
    crawl = Thread.new { Timeout.timeout(CRAWL_SECONDS) { HomepageCrawl.new(site.domain, public_only: true).call } rescue nil }
    rdap = Thread.new { site.registered_on ? nil : registration(site.domain) }
    result = crawl.value
    date = rdap.value
    site.apply_crawl!(result) if result
    site.update_columns(registered_on: date) if date
    site.reload
  end

  # Old details: queue a fresh read in the background, at most once a day per site.
  def refresh_later(site)
    return if site.crawled_at.nil? || site.crawled_at > STALE_AFTER.ago || site.claimed_at
    return unless Rails.cache.write("site-refresh:#{site.id}", true, unless_exist: true, expires_in: 1.day)
    SiteRefreshJob.perform_later(site.id)
  end

  def registration(domain)
    Timeout.timeout(RDAP_SECONDS) do
      checker = TldCheck.new("x")
      checker.send(:lookup, domain, domain.split(".").last)&.registered_on
    end
  rescue StandardError, Timeout::Error
    nil
  end

  def resolves?(domain)
    dns = Resolv::DNS.new
    dns.timeouts = [1.5, 1.5]
    [domain, "www.#{domain}"].any? do |name|
      dns.getresources(name, Resolv::DNS::Resource::IN::A).any? || dns.getresources(name, Resolv::DNS::Resource::IN::AAAA).any?
    end
  rescue StandardError
    false
  ensure
    dns&.close
  end

  def allowed?(ip)
    key = "site-lookup:#{ip}:#{Time.current.strftime("%Y%m%d%H")}"
    count = Rails.cache.increment(key, 1, expires_in: 1.hour)
    count.nil? || count <= PER_HOUR
  end
end
