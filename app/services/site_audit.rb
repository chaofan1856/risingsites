# A quick health check of a homepage, from the HTML our reader got: what search engines, AI
# search and shared links rely on. => { "title" => true, … }; nil means it doesn't apply.
class SiteAudit
  CHECKS = %w[title description h1 canonical mobile lang share_card structured image_alt https sitemap search_open ai_open].freeze
  AI_AGENTS = %w[gptbot oai-searchbot perplexitybot claudebot].freeze

  def initialize(crawler)
    @crawler = crawler
    @doc = Nokogiri::HTML5(crawler.html.to_s, max_errors: 0, max_tree_depth: 1_000)
  rescue ArgumentError # nested absurdly deep
    @doc = Nokogiri::HTML4(crawler.html.to_s)
  end

  def call = CHECKS.to_h { |c| [ c, send(c) ] }

  def self.score(audit)
    known = audit.values.compact
    known.empty? ? nil : (known.count(true) * 100.0 / known.size).round
  end

  private

  def title = width(text("title")).between?(10, 70)
  def description = width(meta("description")).between?(50, 170)
  def h1 = @doc.css("h1").count { |h| h.text.strip.present? || h.at_css("img[alt]") } == 1
  def canonical = @doc.at_css('link[rel~="canonical"][href]').present?
  def mobile = meta("viewport").match?(/width|initial-scale/)
  def lang = @doc.at_css("html")&.[]("lang").present?
  def share_card = property("og:title").present? && property("og:image").present?
  def structured = @doc.at_css('script[type="application/ld+json"], [itemscope]').present?
  def https = @crawler.address.to_s.start_with?("https://")
  def sitemap = @crawler.robots.to_s.match?(/^\s*sitemap\s*:/i)
  def search_open = (meta("robots").downcase.split(/[\s,]+/) & %w[noindex none]).empty?
  def ai_open = AI_AGENTS.none? { |a| @crawler.closed_to?(a) }

  def image_alt
    images = @doc.css("img")
    images.count { |i| i.key?("alt") } >= images.size * 0.9 if images.any?
  end

  # Chinese, Japanese and Korean characters say, and take up, twice as much.
  def width(s) = s.size + s.scan(/[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]/).size
  def text(css) = @doc.at_css(css)&.text.to_s.squish
  def meta(name) = @doc.css("meta[name]").find { |m| m["name"].casecmp?(name) }&.[]("content").to_s.squish
  def property(name) = @doc.at_css("meta[property=\"#{name}\"], meta[name=\"#{name}\"]")&.[]("content")
end
