# Once a week, for members: reads up to 50 pages of a watched site, one at a time and only
# where robots.txt allows, and lists what is wrong with them.
class SiteScanner
  PAGES = 50
  EVERY = 7.days
  TIME = 150          # seconds for one site at most
  PAUSE = 0.4         # between two pages
  SLOW = 3.0
  THIN = 120          # words; a Chinese, Japanese or Korean character counts as half
  SHOWN = 20
  PROBLEMS = %w[broken no_title same_title no_description same_description h1 thin slow noindex].freeze
  FILES = /\.(?:jpe?g|png|gif|webp|svg|ico|pdf|zip|gz|dmg|exe|mp[34]|webm|css|js|json|xml|rss|txt|csv|docx?|xlsx?|pptx?)\z/i

  Page = Struct.new(:url, :code, :seconds, :title, :description, :h1, :words, :noindex, :links, keyword_init: true)

  def initialize(site, crawler: HomepageCrawl.new(site.domain, public_only: true), pause: PAUSE)
    @site = site
    @crawler = crawler
    @pause = pause
  end

  def call
    scan = SiteScan.create_or_find_by!(site: @site)
    status = @crawler.call.status
    # Not readable: says so on the page, and is tried again next week.
    report = status == :ok ? examine(pages) : { "status" => status.to_s }
    report["status"] = "refused" if report["pages"] == 0
    scan.update!(report: report, scanned_at: Time.current)
    report
  end

  # A share of all checks passed, 0 to 100.
  def self.score(report)
    return unless report["pages"].to_i.positive?
    failed = report["problems"].sum { |_, p| p["count"] }
    (100 - failed * 100.0 / (report["pages"] * PROBLEMS.size)).round.clamp(0, 100)
  end

  private

  def pages
    stop = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TIME
    home = tidy(@crawler.address)
    queue = [ home ].compact # nil: the domain forwards to another one
    queued = queue.to_set
    from_map = SitemapWatch.urls(@crawler, PAGES).filter_map { |u| tidy(u) }
    done = []
    until queue.empty? || done.size >= PAGES || Process.clock_gettime(Process::CLOCK_MONOTONIC) > stop
      page = visit(queue.shift)
      next unless page
      break if page == :refused
      done << page
      # Links people can click come first; the sitemap fills up what is left.
      (page.links + (done.one? ? from_map : [])).each { |u| queue << u if queued.size < 2_000 && queued.add?(u) }
      sleep @pause if @pause.positive?
    end
    done
  end

  def visit(url)
    r = @crawler.visit(url) or return
    return :refused if r[:code].in?([ 401, 403, 429, 503 ])
    return if r[:code] < 400 && !r[:html]
    return Page.new(url: url, code: r[:code], links: []) if r[:code] >= 400
    doc = Nokogiri::HTML5(r[:body], max_errors: 0, max_tree_depth: 1_000)
    links = doc.css("a[href]").filter_map { |a| tidy(URI.join(r[:address], a["href"].to_s.strip).to_s) rescue nil }.uniq
    robots = meta(doc, "robots").downcase.split(/[\s,]+/)
    canonical = tidy(doc.at_css('link[rel~="canonical"]')&.[]("href").to_s)
    title = doc.at_css("title")&.text.to_s.squish
    h1 = doc.css("h1").size
    doc.css("script, style, noscript, template").remove
    text = doc.at_css("body")&.text.to_s
    cjk = text.scan(/[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]/).size
    page = Page.new(url: url, code: r[:code], seconds: r[:seconds], title: title, description: meta(doc, "description"), h1: h1,
                    words: text.gsub(/[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]/, " ").split.size + cjk / 2, noindex: robots.intersect?(%w[noindex none]), links: links)
    # A copy that names another page as the original isn't judged, only followed.
    canonical && canonical != tidy(r[:address]) && canonical != url ? page.tap { |p| p.title = p.description = nil } : page
  rescue ArgumentError # nested absurdly deep
    nil
  end

  def examine(pages)
    read = pages.reject { |p| p.code >= 400 }
    own = read.reject { |p| p.title.nil? } # not copies
    hidden, own = own.partition(&:noindex) # login pages and the like: only that they are closed matters
    found = {
      "broken" => pages - read,
      "no_title" => own.select { |p| p.title.empty? }, "same_title" => same(own, :title),
      "no_description" => own.select { |p| p.description.empty? }, "same_description" => same(own, :description),
      "h1" => own.select { |p| p.h1 != 1 }, "thin" => own.select { |p| p.words < THIN },
      "slow" => read.select { |p| p.seconds > SLOW }, "noindex" => hidden
    }
    { "status" => "ok", "pages" => pages.size, "problems" => found.reject { |_, p| p.empty? }.transform_values { |p| { "count" => p.size, "urls" => p.first(SHOWN).map(&:url) } } }
  end

  def same(pages, field) = pages.reject { |p| p[field].blank? }.group_by(&field).values.select { |g| g.size > 1 }.flatten
  def meta(doc, name) = doc.css("meta[name]").find { |m| m["name"].casecmp?(name) }&.[]("content").to_s.squish

  # The address without #part and ?query, or nil for files and other sites.
  def tidy(url)
    uri = URI(url)
    return unless uri.is_a?(URI::HTTP) && uri.host && @crawler.own?(uri.host)
    path = uri.path.presence || "/"
    return if path.match?(FILES) || path.start_with?("/cdn-cgi/") || url.size > 400
    "#{uri.scheme}://#{uri.host.downcase}#{path}"
  rescue URI::InvalidURIError
    nil
  end
end
