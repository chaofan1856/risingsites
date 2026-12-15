# Figures for one category, or for all of them at once.
class CategoryStats
  # Summing a year and a half of ranks for every listed site takes ~0.5 s, so both
  # results are kept until the data month changes (script/reclassify.rb clears the cache).
  def self.totals_by_month(months)
    since = DataMonth.current << (months - 1)
    rows = Rails.cache.fetch(["category-totals", DataMonth.current, months], expires_in: 6.hours) do
      MonthlyRank.joins(:site).merge(Site.visible).where("monthly_ranks.month >= ?", since)
        .group("sites.category", "monthly_ranks.month").sum(:visits).to_a
    end
    rows.each_with_object(Hash.new { |h, k| h[k] = {} }) { |((cat, month), v), h| h[cat][month] = v }
  end

  def self.overview
    Rails.cache.fetch(["category-overview", DataMonth.current], expires_in: 6.hours) { build_overview }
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
  def count = @count ||= scope.count
  def visits = @visits ||= scope.sum(:latest_visits)
  def share = (all = Site.visible.sum(:latest_visits).to_f).zero? ? 0 : visits / all
  def median_growth = scope.where.not(growth_3m: nil).pick(Arel.sql("percentile_cont(0.5) WITHIN GROUP (ORDER BY growth_3m)"))
  def growing_share = count.zero? ? 0 : scope.where("growth_3m > 0").count.to_f / count
  def new_count = Site.newly_listed.where(category: key).count
  def paying_count = Site.monetized.where(category: key).count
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
