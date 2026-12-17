# Where a rank sits among the visible sites, overall and in its category, without counting
# rows on every page view. A site page used to run seven COUNTs over ~500k sites (category
# rank three times, category size twice, the percentile twice), about 1.5 s on the server.
# The sorted ranks are read once per process and kept for an hour or until the data month
# changes, so a site hidden in the admin drops out within the hour.
module RankIndex
  TTL = 3600
  LOCK = Mutex.new

  module_function

  # Visible sites in the category ranked better than `rank`, plus one.
  def category_rank(category, rank) = lower_count(data[:by_category][category] || [], rank) + 1

  def category_total(category) = (data[:by_category][category] || []).size

  # Share of visible sites ranked below `rank`, 0..100; nil when there are none.
  def percentile(rank)
    all = data[:all]
    return if all.empty?
    below = all.size - upper_count(all, rank)
    ((below.to_f / all.size) * 100).round
  end

  def reset! = LOCK.synchronize { @data = nil }

  def data
    return build if Rails.env.test? # tests change sites inside transactions
    LOCK.synchronize do
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      month = DataMonth.current
      if @data.nil? || @month != month || now - @built_at > TTL
        @data = build
        @month = month
        @built_at = now
      end
      @data
    end
  end

  def build
    rows = Site.visible.pluck(:category, :latest_rank)
    by_category = Hash.new { |h, k| h[k] = [] }
    rows.each { |cat, rank| by_category[cat] << rank }
    by_category.each_value(&:sort!)
    { all: rows.map(&:last).sort!, by_category: by_category.to_h }
  end

  # How many values in the sorted array are < x, and <= x.
  def lower_count(sorted, x) = sorted.bsearch_index { |v| v >= x } || sorted.size
  def upper_count(sorted, x) = sorted.bsearch_index { |v| v > x } || sorted.size
end
