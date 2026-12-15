# Finds sites by domain, name or description, best matches first.
class SiteSearch
  SORTS = %w[relevance visits growth].freeze

  def self.normalize(q)
    q.to_s.strip.downcase.sub(%r{\Ahttps?://}, "").sub(/\Awww\./, "").split("/").first.to_s[0, 100]
  end

  def initialize(q, category: nil, sort: nil)
    @q = self.class.normalize(q)
    @category = category.presence_in(Site::CATEGORIES)
    @sort = sort.presence_in(SORTS) || "relevance"
  end

  attr_reader :q, :category, :sort

  def exact
    @exact ||= Site.visible.find_by(domain: q) if q.present?
  end

  # Words are matched separately, so "video editor" also finds "an online editor for video".
  def terms = q.split(/\s+/).reject(&:blank?).first(5)

  def base
    return Site.none if q.blank?
    terms.reduce(Site.visible) do |scope, term|
      scope.where("domain ILIKE :l OR name ILIKE :l OR description ILIKE :l", l: "%#{Site.sanitize_sql_like(term)}%")
    end
  end

  # Categories and countries whose name (in any of the six languages) matches the search,
  # so "日本", "japan" or "AI 工具" also offers that board. [[:category, "ai"], [:country, "JP"]]
  def topics
    return [] if q.size < 2
    found = Site::CATEGORIES.select { |c| topic_match?(I18n.available_locales.map { |l| I18n.t("categories.#{c}", locale: l) } + [c]) }
                            .map { |c| [:category, c] }
    countries = CountryStats.overview.map { |c| c[:code] }
    found += countries.select { |code| topic_match?(I18n.available_locales.map { |l| I18n.t("countries.#{code}", locale: l, default: "") } + [code]) }
                      .map { |code| [:country, code] }
    found.first(4)
  end

  def category_counts = base.group(:category).count

  def scope
    s = base.in_category(category)
    case sort
    when "visits" then s.order(:latest_rank)
    when "growth" then s.order(Arel.sql("growth_3m DESC NULLS LAST"), :latest_rank)
    else
      prefix = "#{Site.sanitize_sql_like(q)}%"
      contains = "%#{Site.sanitize_sql_like(q)}%"
      # Every word in the domain or name beats words found only in the description.
      in_title = terms.map { |t| Site.sanitize_sql_array(["(domain || ' ' || coalesce(name, '')) ILIKE ?", "%#{Site.sanitize_sql_like(t)}%"]) }.join(" AND ")
      relevance = Site.sanitize_sql_array([
        "CASE WHEN domain ILIKE ? THEN 0 WHEN domain ILIKE ? THEN 1 WHEN name ILIKE ? THEN 2 WHEN #{in_title} THEN 3 ELSE 4 END", prefix, contains, contains
      ])
      s.order(Arel.sql(relevance), :latest_rank)
    end
  end

  # Close spellings of the name part, for "did you mean".
  def suggestions(limit = 5)
    label = q.split(".").first.to_s
    return [] if label.size < 3
    Site.visible.order(:latest_rank).limit(5_000).pluck(:domain).filter_map { |d|
      dist = DidYouMean::Levenshtein.distance(label, d.split(".").first)
      [dist, d] if dist.positive? && dist <= (label.size >= 7 ? 2 : 1) || (d.split(".").first == label && d != q)
    }.sort.first(limit).map(&:last)
  end

  def topic_match?(names)
    names.compact_blank.any? do |name|
      n = name.downcase
      n == q || (q.size >= 3 && n.include?(q)) || (n.size >= 2 && q.include?(n) && q.size <= n.size + 3)
    end
  end

  def looks_like_domain? = q.match?(/\A[a-z0-9-]+(\.[a-z0-9-]+)+\z/)
end
