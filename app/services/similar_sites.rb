# Sites like a given one, best first. A site scores for:
#   - sharing the distinctive words of its name and description (words on more than
#     COMMON sites, like "free" or "online", say nothing and are left out),
#   - the same finer topic, then the same category,
#   - a similar amount of traffic, the same page language and the same country.
# Other domains of the same brand (google.de for google.com) are left out: they're the same site.
class SimilarSites
  COMMON = 150     # a word on more sites than this doesn't count
  MAX_WORDS = 16   # the first distinctive words of the name and description

  def self.common_words
    Rails.cache.fetch(["similar-common-words", DataMonth.current], expires_in: 1.day) do
      Site.connection.select_values(<<~SQL).to_set
        SELECT word FROM ts_stat($$SELECT search_vector FROM sites WHERE #{Site::VISIBLE_SQL}$$) WHERE ndoc > #{COMMON}
      SQL
    end
  end

  def initialize(site)
    @site = site
  end

  def call(limit = 6)
    return Site.none if @site.id.nil?
    words = keywords
    cat = @site.category.presence_in(Site::CATEGORIES - ["other"])
    return Site.none if words.empty? && cat.nil?

    lang = @site.html_lang.to_s.split("-").first.presence
    # Every value goes in as a bind (?), never into the SQL text.
    vals = { q: words.map { |w| "'#{w.gsub("'", "''")}'" }.join(" | "), cat: cat.to_s, sub: @site.subcategory.to_s,
             lang: lang.to_s, country: @site.country.to_s, visits: [@site.latest_visits.to_i, 1].max }
    has_q = words.any?
    match = []
    match << "sites.search_vector @@ to_tsquery('simple', :q)" if has_q
    match << "sites.category = :cat" if cat
    score = [
      (has_q ? "6 * ts_rank(sites.search_vector, to_tsquery('simple', :q))" : "0"),
      "CASE WHEN :cat <> '' AND sites.category = :cat AND sites.subcategory = :sub THEN 0.5 ELSE 0 END",
      "CASE WHEN :cat <> '' AND sites.category = :cat THEN 0.3 ELSE 0 END",
      "CASE WHEN :lang <> '' AND split_part(sites.html_lang, '-', 1) = :lang THEN 0.15 ELSE 0 END",
      "CASE WHEN :country <> '' AND sites.country = :country THEN 0.1 ELSE 0 END",
      "0.2 * greatest(0, 1 - abs(ln(greatest(sites.latest_visits, 1)::float / :visits)) / ln(1000))"
    ].join(" + ")

    Site.visible.where.not(id: @site.id)
        .where("split_part(sites.domain, '.', 1) <> ?", @site.domain.split(".").first)
        .where(match.join(" OR "), vals)
        .select(Site.sanitize_sql_array(["sites.*, (#{score}) AS similarity", vals]))
        .order(Arel.sql("similarity DESC, sites.latest_rank ASC"))
        .limit(limit)
  end

  # The site's own distinctive words, in the order they first appear (name first).
  def keywords
    rows = Site.connection.select_rows(<<~SQL)
      SELECT lexeme, positions[1] FROM unnest((SELECT search_vector FROM sites WHERE id = #{@site.id.to_i}))
    SQL
    common = self.class.common_words
    rows.sort_by { |_, pos| pos.to_i }.map(&:first)
        .select { |w| w.length >= 3 && w.length <= 30 && !w.match?(/\A[\d.,_-]+\z/) && !common.include?(w) }
        .first(MAX_WORDS)
  end
end
