require "zlib"

# Notices new pages on a site from its own sitemap. Each sitemap file is compared with itself,
# so a file we haven't seen before (or one that was rewritten) only sets the starting point.
class SitemapWatch
  EVERY = 20.hours
  FILES = 8               # sitemap files read per site
  URLS = 10_000           # a longer file is left out
  MAX_BYTES = 6_000_000
  SHOWN = 10
  REWRITE = 200           # this many new addresses, and most of the file: a move, not news
  LIKELY = /blog|post|news|article|page|product|guide|docs|help|changelog/i

  def initialize(site, crawler)
    @site = site
    @crawler = crawler
    @scan = SiteScan.create_or_find_by!(site: site)
  end

  # => { "count" => 3, "urls" => [...] } or nil
  def call
    return if @scan.maps_at && @scan.maps_at > EVERY.ago
    known = @scan.maps
    now = {}
    fresh = []
    files(known.keys).each do |file, urls|
      marks = urls.to_h { |u| [ Zlib.crc32(u), u ] }
      now[file] = marks.keys
      next unless known[file]
      added = marks.except(*known[file]).values
      fresh.concat(added) unless added.size > REWRITE && added.size > urls.size / 2
    end
    # A page that only moved from one file to another isn't new.
    old = known.values.flatten.to_set
    fresh = fresh.uniq.reject { |u| old.include?(Zlib.crc32(u)) }
    # A file that didn't load today keeps what it had.
    @scan.update!(maps: known.slice(*(@listed & known.keys)).merge(now), map_pages: now.values.flatten.uniq.size.nonzero? || @scan.map_pages, maps_at: Time.current)
    { "count" => fresh.size, "urls" => fresh.first(SHOWN) } if fresh.any?
  end

  # Addresses listed by the sitemap, for SiteScanner.
  def self.urls(crawler, limit) = allocate.tap { |w| w.instance_variable_set(:@crawler, crawler) }.send(:files, []).values.flatten.uniq.first(limit)

  private

  # { file => [page addresses] }
  def files(known)
    @listed = []
    starts = @crawler.robots.to_s.scan(/^\s*sitemap\s*:\s*(\S+)/i).flatten.uniq.first(FILES)
    starts = [ URI.join(@crawler.address, "/sitemap.xml").to_s ] if starts.empty?
    children = []
    pages = {}
    starts.each do |url|
      body = @crawler.file(url, max: MAX_BYTES) or (@listed << url; next)
      locs = locations(body)
      if body.include?("<sitemapindex") then children.concat(locs)
      else
        @listed << url
        pages[url] = locs if locs.any? && locs.size <= URLS
      end
    end
    chosen = children.uniq.sort_by.with_index { |u, i| [ known.include?(u) ? 0 : 1, u.match?(LIKELY) ? 0 : 1, i ] }.first([ FILES - pages.size, 0 ].max)
    @listed.concat(chosen)
    chosen.each do |url|
      locs = locations(@crawler.file(url, max: MAX_BYTES).to_s)
      pages[url] = locs if locs.any? && locs.size <= URLS
    end
    pages
  end

  def locations(xml) = xml.scan(%r{<loc>\s*(?:<!\[CDATA\[)?\s*(https?://[^<\]\s]+)}i).flatten.map { |u| CGI.unescapeHTML(u) }.uniq
end
