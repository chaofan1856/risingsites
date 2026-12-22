# robots.txt and XML sitemaps. Every page is listed in each language, with hreflang alternates.
class SeoController < ActionController::Base
  SITES_PER_FILE = 5_000 # x 6 languages = 30,000 URLs, under the 50,000 limit

  before_action { expires_in 6.hours, public: true }

  # While 后台 → SEO → 允许搜索引擎收录 is off, the whole site is closed to crawlers.
  def robots
    expires_in 1.hour, public: true
    rules = if Setting.get("seo.indexing")
      ["Disallow: #{BotGuard::TRAP_PATH}", "Disallow: /search", "Disallow: /*/search", "Disallow: /badge/", "Disallow: /claims/", "Disallow: /*/claims/", "Disallow: /admin"]
    else
      ["Disallow: /"]
    end
    # Crawlers that harvest pages for AI training or SEO databases: not welcome (BotGuard also blocks them).
    closed = %w[GPTBot CCBot ClaudeBot anthropic-ai Google-Extended Bytespider AhrefsBot SemrushBot MJ12bot DotBot DataForSeoBot]
    blocked = closed.map { |a| "User-agent: #{a}\nDisallow: /\n" }.join("\n")
    render plain: "#{blocked}\nUser-agent: *\n#{rules.join("\n")}\n\nSitemap: #{sitemap_url}\n", content_type: "text/plain"
  end

  def index
    @files = [sitemap_pages_url] + (1..site_files).map { |n| sitemap_sites_url(n: n) }
    @files << sitemap_articles_url if Article.published.exists?
    render :index, formats: :xml
  end

  def pages
    @entries = static_routes.map { |name, args| [->(l) { send("#{name}_url", **args, locale: l) }, nil] }
    @entries << [->(l) { membership_url(locale: l) }, nil] if Billing.ready?
    @entries += Site::CATEGORIES.map { |c| [->(l) { category_url(id: c, locale: l) }, nil] }
    @entries += CountryStats.overview.map { |c| [->(l) { country_url(code: c[:code].downcase, locale: l) }, nil] }
    @entries += MonthlyRank.distinct.pluck(:month).map { |m| [->(l) { report_url(month: m.strftime("%Y-%m"), locale: l) }, m.next_month] }
    @entries += WeeklyReport.newest.pluck(:week, :updated_at).map { |w, at| [->(l) { weekly_report_url(week: w.iso8601, locale: l) }, at.to_date] }
    render :urls, formats: :xml
  end

  # Each article in the languages it is published in, with those translations as alternates.
  def articles
    @articles = Article.published.order(:slug, :locale).pluck(:slug, :locale, :updated_at).group_by(&:first)
    render :articles, formats: :xml
  end

  def sites
    n = params[:n].to_i
    return head(:not_found) unless n.between?(1, site_files)
    rows = Site.visible.order(:latest_rank).offset((n - 1) * SITES_PER_FILE).limit(SITES_PER_FILE).pluck(:domain, :updated_at)
    @entries = rows.map { |d, at| [->(l) { site_url(id: d, locale: l) }, at.to_date] }
    render :urls, formats: :xml
  end

  private

  def site_files = [(Site.visible.count / SITES_PER_FILE.to_f).ceil, 1].max

  def static_routes
    %i[root boards trending yearly newly_listed top monetized categories countries reports weekly_reports articles compare tld_check
       methodology faq about advertise badges contact privacy terms].map { |r| [r, {}] }
  end

  # The default language has no prefix.
  helper_method def locales = I18n.available_locales.map { |l| l == I18n.default_locale ? nil : l }

  helper_method def hreflang(l) = helpers.html_lang(l || I18n.default_locale)
end
