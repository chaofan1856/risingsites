# Finds a site's pricing page from its homepage and reads the prices on it. Pages that build
# their prices with scripts show none to us; those are left alone.
class PricePage
  WORDS = /pricing|prices?|plans?|tarifs?|precios|planes|preise|preços|prezzi|тариф|цены|料金|プラン|価格|요금|가격|价格|價格|定价|套餐/i
  PATH = %r{/(?:[a-z]{2}(?:-[a-z]{2})?/)?(?:pricing|prices?|plans?|plans-and-pricing|plans-pricing|tarifs?|precios|planes|preise|precos|prezzi|tarify|price-list)(?:/|\.html?|\.php)?\z}i
  AMOUNT = /(?:US\$|[$€£¥￥₩₽₹])\s?\d[\d.,\u00a0\u202f]*\d|(?:US\$|[$€£¥￥₩₽₹])\s?\d|\d[\d.,\u00a0\u202f]*\s?(?:€|₽|₩|円|元|원|руб\.?)/
  MAX = 40

  # known: the address found before.
  def initialize(crawler, known: nil)
    @crawler = crawler
    @known = known
  end

  # => { url:, prices: [...] } or nil when there is no such page, or no price on it.
  def call
    url = @known || self.class.link(@crawler.html, @crawler.address) or return
    html = @crawler.read(url) or return
    prices = self.class.prices(html)
    { url: url, prices: prices } if prices.any?
  end

  class << self
    def link(html, base)
      return if html.blank? || base.blank?
      links = html.scan(%r{<a\b[^>]*?\bhref\s*=\s*["']([^"'#]+)[^>]*>(.*?)</a>}im).first(600).filter_map do |href, text|
        uri = URI.join(base, href.strip) rescue next
        next unless uri.is_a?(URI::HTTP) && uri.userinfo.nil? && uri.to_s.size < 500
        words = text.gsub(/<[^>]+>/, " ").squish
        score = (uri.path.match?(PATH) ? 2 : 0) + (words.size < 30 && words.match?(WORDS) ? 1 : 0)
        uri.query = uri.fragment = nil
        [ score, uri.to_s ] if score.positive?
      end
      best = links.max_by(&:first) or return
      best.last if best.first >= 2 || links.count { |_, u| u == best.last }.positive? && best.last.match?(WORDS)
    end

    def prices(html)
      text = html.gsub(%r{<(script|style|noscript|template)\b.*?</\1>}im, " ").gsub(/<!--.*?-->/m, " ").gsub(%r{</?(?:span|sup|sub|b|strong|small|em|i)\b[^>]*>}i, "").gsub(/<[^>]+>/, " ")
      CGI.unescapeHTML(text).gsub("&nbsp;", " ").scan(AMOUNT).map { |p| p.gsub(/[[:space:]]/, "").delete_suffix(".").delete_suffix(",") }.uniq.first(MAX).sort
    end
  end
end
