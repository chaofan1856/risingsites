module ApplicationHelper
  # The boards in menu order, with their paths (extra url params go to every path).
  def board_paths(**params)
    { trending: trending_path(params), yearly: yearly_path(params), newly_listed: newly_listed_path(params),
      top: top_path(params), monetized: monetized_path(params) }
  end

  # Big-number units per language, largest first.
  NUMBER_UNITS = {
    zh: [[1e8, " 亿"], [1e4, " 万"]],
    ja: [[1e8, "億"], [1e4, "万"]],
    ko: [[1e8, "억"], [1e4, "만"]],
    ru: [[1e9, " млрд"], [1e6, " млн"], [1e3, " тыс."]],
    es: [[1e9, " mil M"], [1e6, " M"], [1e3, " mil"]],
    en: [[1e9, "B"], [1e6, "M"], [1e3, "K"]]
  }.freeze

  def number_units = NUMBER_UNITS[I18n.locale] || NUMBER_UNITS[:en]

  def compact_number(n)
    return t("site.unavailable") if n.nil?
    unit = number_units.find { |base, _| n >= base }
    unit ? "#{trim(n / unit[0])}#{unit[1]}" : number_with_delimiter(n)
  end

  # Language menu, in the order shown.
  LANGUAGE_NAMES = {
    zh: { name: "简体中文", short: "中文", html: "zh-CN" },
    en: { name: "English", short: "EN", html: "en" },
    ja: { name: "日本語", short: "日本語", html: "ja" },
    ko: { name: "한국어", short: "한국어", html: "ko" },
    es: { name: "Español", short: "ES", html: "es" },
    ru: { name: "Русский", short: "RU", html: "ru" }
  }.freeze

  def html_lang(locale = I18n.locale) = LANGUAGE_NAMES.dig(locale.to_sym, :html) || locale.to_s

  def long_date(date)
    case I18n.locale
    when :zh, :ja then "#{date.year}年#{date.month}月#{date.day}日"
    when :ko then "#{date.year}년 #{date.month}월 #{date.day}일"
    else I18n.l(date, format: :long)
    end
  end

  def growth_badge(pct)
    return tag.span("–", class: "growth flat") if pct.nil?
    value = (pct * 100).round
    cls = value.positive? ? "up" : (value.negative? ? "down" : "flat")
    sign = ""
    tag.span("#{sign}#{number_with_delimiter(value.abs)}%", class: "growth #{cls}")
  end

  def rank_delta(delta)
    return tag.span("–", class: "growth flat") if delta.nil? || delta.zero?
    cls = delta.positive? ? "up" : "down"
    arrow = delta.positive? ? "▲" : "▼"
    tag.span("#{arrow} #{number_with_delimiter(delta.abs)}", class: "delta #{cls}")
  end

  # A full date in the page's language (Rails ships no date formats for most of them).
  def date_label(date)
    return "" unless date
    case I18n.locale
    when :zh, :ja then "#{date.year}年#{date.month}月#{date.day}日"
    when :ko then "#{date.year}년 #{date.month}월 #{date.day}일"
    when :en then date.strftime("%b %-d, %Y")
    when :ru then date.strftime("%d.%m.%Y")
    else date.strftime("%d/%m/%Y")
    end
  end

  def month_label(date, short: false)
    return "" unless date
    case I18n.locale
    when :zh, :ja then short ? "#{date.year % 100}/#{date.month}" : "#{date.year}年#{date.month}月"
    when :ko then short ? "#{date.year % 100}.#{date.month}" : "#{date.year}년 #{date.month}월"
    when :en then short ? date.strftime("%b %y") : date.strftime("%b %Y")
    else
      abbr = I18n.t("date.abbr_month_names")[date.month]
      short ? "#{abbr} #{date.year % 100}" : "#{abbr} #{date.year}"
    end
  end

  def age_label(months)
    return t("site.unavailable") if months.nil?
    months < 24 ? t("months_short", n: [months, 1].max) : t("years_short", n: months / 12)
  end

  CATEGORY_ICONS = { "ai" => :sparkles, "dev" => :code, "design" => :palette, "productivity" => :zap, "finance" => :wallet, "ecommerce" => :bag,
                     "education" => :book, "media" => :newspaper, "social" => :users, "games" => :gamepad, "travel" => :plane, "health" => :heart_pulse, "gov" => :landmark, "business" => :building, "other" => :globe,
                     "books" => :book_open, "food" => :utensils, "auto" => :car, "jobs" => :briefcase, "realestate" => :house }.freeze
  CATEGORY_COLORS = { "ai" => "#7c3aed", "dev" => "#2563eb", "design" => "#db2777", "productivity" => "#d97706", "finance" => "#059669", "ecommerce" => "#ea580c",
                      "education" => "#4f46e5", "media" => "#dc2626", "social" => "#0891b2", "games" => "#c026d3", "travel" => "#0284c7", "health" => "#e11d48", "gov" => "#0f766e", "business" => "#65a30d", "other" => "#64748b",
                      "books" => "#9333ea", "food" => "#f97316", "auto" => "#475569", "jobs" => "#0d9488", "realestate" => "#b45309" }.freeze

  def category_icon(key) = icon(CATEGORY_ICONS[key.to_s] || :folder)
  def subcategory_label(category, sub) = t("subcat.#{category}.#{sub}", default: sub.to_s)
  # "Media · News" for a site with a finer topic, else just the category.
  def site_topic(site) = [category_label(site.category), (subcategory_label(site.category, site.subcategory) if site.subcategory)].compact.join(" · ")
  # Inline style giving a category tile its own accent colour (used by .cat-icon / .cat-hero-icon).
  def category_style(key) = "--c: #{CATEGORY_COLORS[key.to_s] || "#64748b"}"

  # The site's description, or for one without: its category and world rank, so a list row
  # or a site page never shows an empty line.
  def site_blurb(site)
    return site.description if site.description.present? && site.description.match?(/[^[:space:]\u200b]/)
    return "" unless site.latest_rank
    rank = number_with_delimiter(site.latest_rank)
    site.category.in?([nil, "other"]) ? t("site.auto_desc_plain", rank: rank) : t("site.auto_desc", category: category_label(site.category), rank: rank)
  end

  # A signed-in visitor's picture (from Google), or the first letter of their name.
  def user_avatar(user, size: 32)
    if user.avatar_url.present?
      image_tag(user.avatar_url, alt: "", width: size, height: size, class: "user-avatar", referrerpolicy: "no-referrer", loading: "lazy")
    else
      tag.span(user.display_name.first.upcase, class: "user-avatar letter", style: "width:#{size}px;height:#{size}px;font-size:#{(size * 0.45).round}px", aria: { hidden: true })
    end
  end

  def category_label(key)
    key.present? ? t("categories.#{key}", default: key) : ""
  end

  def site_avatar(site, size: 28)
    hue = site.domain.sum % 360
    tag.span(site.domain[0].upcase, class: "avatar", style: "--h:#{hue};width:#{size}px;height:#{size}px;font-size:#{(size * 0.45).round}px", aria: { hidden: true })
  end

  def country_name(code) = code.present? ? t("countries.#{code}", default: code) : ""

  # Emoji flag for an ISO country code; international bodies get a globe.
  def country_flag(code)
    return "" if code.blank?
    return icon(:globe) if code == "INT"
    code.upcase.chars.map { |c| (c.ord + 127_397).chr(Encoding::UTF_8) }.join
  end

  # Small flag shown after a domain in lists; full: true adds the country name.
  def flag_tag(site, full: false)
    code = site.try(:country)
    return "" if code.blank?
    name = country_name(code)
    if full
      body = safe_join([tag.span(country_flag(code), class: "flag", aria: { hidden: true }), name], " ")
      CountryStats.find(code) ? link_to(body, country_path(code: code.downcase), class: "chip country-chip") : tag.span(body, class: "chip country-chip")
    else
      tag.span(country_flag(code), class: "flag", title: name, role: "img", aria: { label: name })
    end
  end

  def locale_switch_path(locale)
    url_for(request.query_parameters.merge(locale: locale == I18n.default_locale ? nil : locale, only_path: true))
  end

  def nav_link(key, path)
    link_to t("nav.#{key}"), path, class: ("active" if current_page?(path))
  end

  def pct_text(x)
    v = (x * 100).round
    "#{'+' if v.positive?}#{number_with_delimiter(v)}%"
  end

  def rank_no(n) = format("%02d", n)

  # Plain-language growth status for a 3-month change.
  def growth_status(pct)
    return :new if pct.nil?
    return :fast if pct >= 1
    return :steady if pct >= 0.1
    return :flat if pct > -0.1
    :down
  end

  # "▲ 1.2M" style change in absolute visits.
  def visits_delta(delta)
    return tag.span("–", class: "delta flat") if delta.nil? || delta.zero?
    up = delta.positive?
    tag.span("#{up ? '+' : '−'}#{compact_number(delta.abs)}", class: "delta #{up ? 'up' : 'down'}")
  end

  def side_link(key, path, icon)
    link_to path, class: ["side-link", ("active" if current_page?(path))] do
      safe_join([tag.span(icon, class: "side-icon", aria: { hidden: true }), t("nav.#{key}")])
    end
  end

  private

  def trim(x)
    x >= 100 ? x.round.to_s : format("%.1f", x).sub(/\.0\z/, "")
  end
end
