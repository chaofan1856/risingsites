# Looks at one watched site's homepage and records what changed since last time.
# A change counts once two looks in a row agree, so a page that differs from visit to visit
# (tests, rotating slogans) stays quiet. Down means three failed looks in a row.
class SiteWatcher
  FIELDS = %w[title description payment prices tech layout].freeze
  DOWN_AFTER = 3
  LAYOUT_SIZE = 200       # how many of a page's building blocks are kept
  LAYOUT_MIN = 40         # too simple a page to tell a redesign from
  LAYOUT_SAME = 0.35      # below this share in common, it is a new design

  def initialize(site, crawl: ->(domain) { HomepageCrawl.new(domain, public_only: true) })
    @site = site
    @crawl = crawl
    @check = SiteCheck.create_or_find_by!(site: site)
  end

  # Returns the changes found.
  def call
    crawler = @crawl.call(@site.domain)
    result = crawler.call
    @check.checked_at = Time.current
    case result.status
    when :ok
      changes = looked(snapshot(result, crawler))
      pages = SitemapWatch.new(@site, crawler).call and changes << [ "pages", pages ]
    when :unreachable then changes = failed
    else # it answers, but doesn't let our reader in: only up or down can be told
      changes = back_up
      @check.assign_attributes(status: "blocked", failures: 0, pending: {})
    end
    SiteChange.transaction do
      @check.save!
      changes.map { |kind, details| SiteChange.create!(site: @site, kind: kind, details: details) }
    end
  end

  private

  def snapshot(result, crawler)
    @check.audit = SiteAudit.new(crawler).call
    seen = { "title" => result.name.to_s, "description" => result.description.to_s, "payment" => result.providers.sort, "tech" => TechScan.call(crawler.html).sort, "layout" => self.class.layout(crawler.html) }
    # No prices found (no such page, or it didn't load) says nothing, so it isn't compared.
    if (page = PricePage.new(crawler, known: @check.price_url).call)
      @check.price_url = page[:url]
      seen["prices"] = page[:prices]
    elsif @check.price_url && @check.seen["prices"].present?
      @check.price_url = nil # look for it afresh next time: it may have moved
    end
    seen
  end

  def looked(now)
    changes = back_up
    seen = @check.seen
    pending = {}
    FIELDS.each do |f|
      next unless now.key?(f)
      if !seen.key?(f) || same?(f, seen[f], now[f])
        # A design drifts a little every week; follow it, so only a jump counts.
        seen = seen.merge(f => now[f]) if !seen.key?(f) || f == "layout"
      elsif @check.pending.key?(f) && same?(f, @check.pending[f], now[f])
        changes << [ f, details(f, seen[f], now[f]) ]
        seen = seen.merge(f => now[f])
      else
        pending[f] = now[f]
      end
    end
    pending["tries"] = @check.pending["tries"].to_i + 1 if pending.any?
    @check.assign_attributes(status: "ok", seen: seen, pending: pending, failures: 0)
    changes
  end

  def failed
    @check.failures += 1
    return [] if @check.down_since || @check.failures < DOWN_AFTER
    # Never seen working: it may simply not talk to us, so say so on the page, not by email.
    known = @check.status.in?(%w[ok blocked])
    @check.assign_attributes(status: "down", down_since: Time.current)
    known ? [ [ "down", {} ] ] : []
  end

  def back_up
    since = @check.down_since or return []
    @check.down_since = nil
    [ [ "up", { "since" => since.iso8601 } ] ]
  end

  def same?(field, a, b)
    return a == b unless field == "layout"
    return true if a.size < LAYOUT_MIN || b.size < LAYOUT_MIN
    self.class.likeness(a, b) >= LAYOUT_SAME
  end

  def details(field, from, to)
    case field
    when "payment", "tech" then { "added" => to - from, "removed" => from - to }
    when "prices" then { "added" => to - from, "removed" => from - to, "url" => @check.price_url }
    when "layout" then {}
    else { "from" => from.truncate(200), "to" => to.truncate(200) }
    end
  end

  class << self
    # The page's building blocks (tags with their class names) as numbers. Names with digits or
    # mixed case are often made up anew at every release, so they are left out. Keeping the
    # smallest numbers gives a fair sample of a page of any size.
    def layout(html)
      blocks = Set.new
      html.to_s.scan(/<([a-z][a-z0-9]*)\b[^>]*?\bclass\s*=\s*["']([^"']+)["']/i) do |tag, names|
        names.split.each { |n| blocks << "#{tag.downcase}.#{n}" if n.match?(/\A[a-z][a-z:_-]*\z/) }
      end
      blocks.map { |b| Zlib.crc32(b) }.sort.first(LAYOUT_SIZE)
    end

    # The estimated share of blocks two pages have in common (bottom-k sketch).
    def likeness(a, b)
      union = (a | b).sort.first(LAYOUT_SIZE)
      (union & a & b).size / union.size.to_f
    end
  end
end
