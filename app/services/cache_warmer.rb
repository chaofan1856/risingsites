# Computes the slow, once-a-month figures (category, country and monthly report stats) so
# the first visitors after a data update or a cache clear don't wait 1-2 s per page.
# Run through StatsCache.refresh!: by bin/monthly after the import, and by bin/scheduler
# after edits in the console.
module CacheWarmer
  module_function

  def run(log: nil)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    Site.ranked_count
    Site::BOARD_SCOPES.each_key { |k| Site.board_places(k) }
    Site::BOARD_SCOPES.each { |k, scope| Site.cached_count(k, &scope) }
    Site.cached_count(:rising) { Site.trending.where("growth_3m >= 1") }
    Site.category_counts
    Site.category_leader_ids
    BoardPage.warm
    CategoryStats.overview
    CategoryStats.totals_by_month(18)
    Site::CATEGORIES.each { |c| CategoryStats.new(c).figures }
    CountryStats.overview.each { |c| CountryStats.categories(c[:code]) }
    MonthlyReport.summaries
    MonthlyReport.months.first(3).each do |m|
      r = MonthlyReport.new(m)
      r.stats
      r.categories
      r.highlights
    end
    log&.call("cache warmed in #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(1)} s")
  end
end
