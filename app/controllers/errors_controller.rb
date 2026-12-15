# Pages for addresses that don't exist (404) and for server errors (500).
# Also used as the exceptions app in production, so it must not depend on much.
class ErrorsController < ApplicationController
  skip_around_action :switch_locale
  around_action :error_locale

  # Address words people might type, and where they lead.
  PAGES = {
    "trending" => :trending, "rising" => :trending, "growth" => :trending,
    "new" => :newly_listed, "newest" => :newly_listed, "fresh" => :newly_listed,
    "top" => :top, "top100" => :top, "popular" => :top,
    "monetized" => :monetized, "paid" => :monetized, "revenue" => :monetized,
    "boards" => :boards, "board" => :boards, "rank" => :boards, "ranks" => :boards, "ranking" => :boards, "rankings" => :boards, "leaderboard" => :boards,
    "compare" => :compare, "vs" => :compare, "versus" => :compare,
    "tld-check" => :tld_check, "tld" => :tld_check, "domain" => :tld_check, "domains" => :tld_check, "whois" => :tld_check,
    "categories" => :categories, "category" => :categories, "cat" => :categories,
    "methodology" => :methodology, "method" => :methodology, "how" => :methodology,
    "articles" => :articles, "article" => :articles, "blog" => :articles, "news" => :articles, "posts" => :articles,
    "monthly" => :monthly, "month" => :monthly, "report" => :monthly, "reports" => :monthly, "archive" => :monthly,
    "advertise" => :advertise, "ads" => :advertise, "advertising" => :advertise, "sponsor" => :advertise,
    "badges" => :badges, "badge" => :badges, "widget" => :badges, "embed" => :badges,
    "faq" => :faq, "faqs" => :faq, "help" => :faq, "questions" => :faq, "support" => :faq,
    "about" => :about, "privacy" => :privacy, "terms" => :terms, "tos" => :terms,
    "contact" => :contact, "search" => :search, "sites" => :search, "site" => :search
  }.freeze

  def not_found
    return head(:not_found) unless request.format.html? || request.format == Mime::ALL
    return head(:not_found) if request.path.match?(/\.(png|jpe?g|gif|webp|svg|ico|css|js|map|txt|xml|json|php|env|zip)\z/i)
    segments = request.path.split("/").reject(&:blank?)
    segments.shift if I18n.available_locales.map(&:to_s).include?(segments.first)
    @path = request.env["action_dispatch.original_path"] || request.path
    @guesses = page_guesses(segments)
    @site_guesses = site_guesses(segments)
    @popular = (Site.top.limit(3).pluck(:domain) + Site.trending.limit(4).pluck(:domain)).uniq.first(6)
    render status: :not_found, formats: :html
  rescue ActiveRecord::ActiveRecordError
    @guesses, @site_guesses, @popular = [], [], []
    render status: :not_found, formats: :html
  end

  def internal
    render status: :internal_server_error, formats: :html
  end

  private

  def error_locale(&action)
    path = request.env["action_dispatch.original_path"] || request.path
    first = path.split("/").reject(&:blank?).first
    locale = first.presence_in(I18n.available_locales.map(&:to_s)) || I18n.default_locale
    I18n.with_locale(locale, &action)
  end

  def page_guesses(segments)
    words = segments.flat_map { |s| [s.downcase, *s.downcase.split(/[-_.]/)] }.uniq.first(6)
    keys = words.filter_map do |w|
      next PAGES[w] if PAGES.key?(w)
      next [:category, w] if Site::CATEGORIES.include?(w)
      next if w.size < 3
      best = PAGES.keys.min_by { |k| DidYouMean::Levenshtein.distance(w, k) }
      PAGES[best] if DidYouMean::Levenshtein.distance(w, best) <= (w.size >= 6 ? 2 : 1)
    end
    keys.uniq.first(3).filter_map { |k| page_link(k) }
  end

  def page_link(key)
    return [helpers.category_label(key[1]), category_path(id: key[1])] if key.is_a?(Array)
    case key
    when :trending, :newly_listed, :top, :monetized then [t("boards.#{key}.title"), send("#{key}_path")]
    when :boards then [t("boardsx.all"), boards_path]
    when :compare then [t("nav.compare"), compare_path]
    when :tld_check then [t("nav.tld_check"), tld_check_path]
    when :categories then [t("cat2.index_title"), categories_path]
    when :methodology then [t("nav.methodology"), methodology_path]
    when :monthly then [t("monthly.title"), reports_path]
    when :articles then [t("articles.title"), articles_path]
    when :advertise then [t("adv.title"), advertise_path]
    when :badges then [t("badgepage.title"), badges_path]
    when :faq then [t("faq.title"), faq_path]
    when :about, :privacy, :terms, :contact then [t("#{key}.title"), send("#{key}_path")]
    when :search then [t("nav.search"), search_path]
    end
  end

  def site_guesses(segments)
    word = segments.reverse.find { |s| s.include?(".") } or return []
    search = SiteSearch.new(word)
    return [search.exact.domain] if search.exact
    search.looks_like_domain? ? search.suggestions(3) : []
  end
end
