# The figures worked out over the whole site table (counts, board orders, reports), kept in
# Rails.cache until the data month changes. Working them all out takes half a minute or more,
# so an edit in the console never throws them away. Instead:
#   - drop_pages  the stored pages are left behind at once (they are rebuilt from the figures),
#   - changed!    also asks for new figures. The scheduler container works them out under a
#                 new version while the site keeps answering from the old one, then switches.
# Several edits in a row become one refresh (bin/scheduler waits for a quiet moment).
# Bans, login limits and other counters share Rails.cache and are never touched here.
module StatsCache
  VERSION_KEY = "stats-version".freeze
  PAGES_KEY = "pages-stamp".freeze
  DASHBOARD_KEY = "admin-dashboard".freeze
  FOREVER = 10.years # the store's default is a week

  module_function

  # Until the first refresh there is no version and the plain key is used.
  def fetch(*key, expires_in: DataMonth::STATS_TTL, &block)
    v = version
    Rails.cache.fetch(v ? [ "stats", v, *key ] : key, expires_in: expires_in, &block)
  end

  # Read once per request, so one page never mixes two versions.
  def version
    Current.stats_version = Rails.cache.read(VERSION_KEY) || false if Current.stats_version.nil?
    Current.stats_version || nil
  end

  # Part of every stored page's key (PageCache).
  def pages_stamp = Rails.cache.read(PAGES_KEY)

  def drop_pages = Rails.cache.write(PAGES_KEY, SecureRandom.hex(6), expires_in: FOREVER)

  def changed!
    Rails.cache.delete(DASHBOARD_KEY)
    drop_pages
    request_refresh
  end

  # bin/scheduler watches this file; web and scheduler share storage/.
  def flag = Rails.root.join("storage/scheduler/stats-refresh.requested")

  def request_refresh
    return WarmCacheJob.perform_later unless Rails.env.production?
    FileUtils.mkdir_p(flag.dirname)
    FileUtils.touch(flag)
  rescue SystemCallError => e
    Rails.logger.warn("[cache] no refresh file (#{e.class}); refreshing here")
    WarmCacheJob.perform_later
  end

  # Works everything out under a new version, then switches the site over to it.
  def refresh!(log: nil)
    started = Time.current
    old = version
    fresh = SecureRandom.hex(6)
    Current.set(stats_version: fresh) { CacheWarmer.run(log: log) }
    switch_to(fresh)
    Rails.cache.delete_matched(/\Astats\/(?!#{[ fresh, old ].compact.join("|")})/) # keep the last one for pages being built
    File.delete(flag) if File.exist?(flag) && File.mtime(flag) < started # a later edit needs another round
    CacheWarmer.archive(log: log)
    fresh
  end

  # For import scripts: forget the figures without working them out (bin/monthly does that last).
  def reset! = switch_to(SecureRandom.hex(6))

  def switch_to(version)
    Rails.cache.write(VERSION_KEY, version, expires_in: FOREVER)
    Current.stats_version = version
    Rails.cache.delete(DASHBOARD_KEY)
    drop_pages
  end
end
