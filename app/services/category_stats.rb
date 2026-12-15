# Figures for one category, or for all of them at once.
class CategoryStats
  # Summing a year and a half of ranks for every listed site takes ~0.5 s, so the results
  # are kept until the data month changes (script/reclassify.rb and admin edits clear the cache).
  def self.totals_by_month(months)
    since = DataMonth.current << (months - 1)
    rows = Rails.cache.fetch(["category-totals", DataMonth.current, months], expires_in: DataMonth::STATS_TTL) do
      MonthlyRank.joins(:site).merge(Site.visible).where("monthly_ranks.month >= ?", since)
        .group("sites.category", "monthly_ranks.month").sum(:visits).to_a
    end
    rows.each_with_object(Hash.new { |h, k| h[k] = {} }) { |((cat, month), v), h| h[cat][month] = v }
  end

  def self.overview
    Rails.cache.fetch(["category-overview", DataMonth.current], expires_in: DataMonth::STATS_TTL) { build_overview }
  end

  def self.build_overview
    counts = Site.visible.group(:category).count
    visits = Site.visible.group(:category).sum(:latest_visits)
    medians = Site.visible.where.not(growth_3m: nil).group(:category)
      .pluck(:category, Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY growth_3m)")).to_h
    trend = totals_by_month(12)
    all = visits.values.sum.to_f
    Site::CATEGORIES.map do |c|
      series = trend[c].sort.map(&:last)
      { key: c, count: counts[c].to_i, visits: visits[c].to_i, share: all.zero? ? 0 : visits[c].to_f / all,
        median: medians[c], series: series }
    end
  end

  def initialize(key)
    @key = key
  end

  attr_reader :key

  def scope = Site.visible.where(category: key)

  # The category page's numbers, computed once per data month.
  def figures
    @figures ||= Rails.cache.fetch([ "category-figures", DataMonth.current, key ], expires_in: DataMonth::STATS_TTL) do
      { count: scope.count, visits: scope.sum(:latest_visits), all_visits: Site.visible.sum(:latest_visits),
        median: scope.where.not(growth_3m: nil).pick(Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY growth_3m)")),
        growing: scope.where("growth_3m > 0").count,
        new_count: Site.newly_listed.where(category: key).count, paying_count: Site.monetized.where(category: key).count }
    end
  end

  def count = figures[:count]
  def visits = figures[:visits]
  def share = figures[:all_visits].to_f.zero? ? 0 : visits / figures[:all_visits].to_f
  def median_growth = figures[:median]
  def growing_share = count.zero? ? 0 : figures[:growing].to_f / count
  def new_count = figures[:new_count]
  def paying_count = figures[:paying_count]
  def trend = @trend ||= self.class.totals_by_month(18)[key].sort

  # Sites ranked by category on one of the boards.
  def lists
    {
      trending: Site.trending.where(category: key).includes(:monthly_ranks).limit(8).to_a,
      top: scope.order(:latest_rank).includes(:monthly_ranks).limit(8).to_a,
      newly_listed: Site.newly_listed.where(category: key).includes(:monthly_ranks).limit(8).to_a,
      monetized: Site.monetized.where(category: key).includes(:monthly_ranks).limit(8).to_a
    }
  end
end
