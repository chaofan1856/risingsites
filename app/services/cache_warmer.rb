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
    MonthlyReport.months.first(MonthlyReport::RECENT).each { |m| report(m) }
    log&.call("cache warmed in #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(1)} s")
  end

  # Older issues: up to 18 s each the first time, then kept until the next import. Run after
  # the site has its new figures, and in the background of a deploy.
  def archive(log: nil)
    MonthlyReport.months.drop(MonthlyReport::RECENT).each { |m| report(m) }
    log&.call("past reports ready")
  end

  # Everything a monthly report page shows.
  def report(month)
    r = MonthlyReport.new(month)
    %i[stats categories highlights risers fallers newcomers top].each { |part| r.public_send(part) }
  end
end
