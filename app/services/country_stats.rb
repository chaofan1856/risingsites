# Per-country figures for the country boards, cached per data month.
# A site's country comes from its domain suffix (.jp, .de…) or its page language (HomepageCrawl).
module CountryStats
  MIN_SITES = 20 # countries with fewer listed sites get no board of their own

  module_function

  # [{ code:, count:, visits:, share:, median:, top: [domains] }], largest first.
  def overview
    Rails.cache.fetch(["country-overview", DataMonth.current], expires_in: DataMonth::STATS_TTL) do
      rows = Site.connection.select_all(<<~SQL).to_a
        SELECT country AS code, count(*) AS count, sum(latest_visits) AS visits,
               percentile_cont(0.5) WITHIN GROUP (ORDER BY growth_3m) AS median,
               (array_agg(domain ORDER BY latest_rank))[1:3] AS top
        FROM sites WHERE #{Site::VISIBLE_SQL} AND country IS NOT NULL AND country <> 'INT'
        GROUP BY country HAVING count(*) >= #{MIN_SITES}
        ORDER BY count(*) DESC
      SQL
      total = rows.sum { |r| r["visits"].to_i }.nonzero? || 1
      rows.map do |r|
        top = r["top"].is_a?(String) ? r["top"].delete("{}").split(",") : Array(r["top"])
        { code: r["code"], count: r["count"].to_i, visits: r["visits"].to_i, share: r["visits"].to_f / total,
          median: r["median"]&.to_f, top: top }
      end
    end
  end

  def find(code) = overview.find { |c| c[:code] == code.to_s.upcase }

  def scope(code) = Site.visible.where(country: code.to_s.upcase)

  # Listed sites per category in one country, for the filter chips.
  def categories(code)
    Rails.cache.fetch(["country-cats", DataMonth.current, code], expires_in: DataMonth::STATS_TTL) do
      scope(code).group(:category).order(Arel.sql("count(*) DESC")).count
    end
  end
end
