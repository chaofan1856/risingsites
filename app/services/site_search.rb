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

  def base
    return Site.none if q.blank?
    like = "%#{Site.sanitize_sql_like(q)}%"
    Site.visible.where("domain ILIKE :l OR name ILIKE :l OR description ILIKE :l", l: like)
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
      relevance = Site.sanitize_sql_array([
        "CASE WHEN domain ILIKE ? THEN 0 WHEN domain ILIKE ? THEN 1 WHEN name ILIKE ? THEN 2 ELSE 3 END", prefix, contains, contains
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

  def looks_like_domain? = q.match?(/\A[a-z0-9-]+(\.[a-z0-9-]+)+\z/)
end
