# The month the latest list describes (the first day of that month).
# Each server process re-reads it at most once a minute, so a monthly import shows up
# without a restart (the month index makes the lookup cheap).
module DataMonth
  RECHECK = 60 # seconds
  # Figures computed from one month's data never change until the next import (which moves
  # the month in every cache key) or an admin edit (which clears the cache), so keep them.
  STATS_TTL = 35.days

  def self.current
    if @current.nil? || @checked_at < Process.clock_gettime(Process::CLOCK_MONOTONIC) - RECHECK
      month = MonthlyRank.maximum(:month) || Date.current.beginning_of_month.prev_month
      @issue_number = nil if month != @current
      @current = month
      @checked_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
    @current
  end

  # Issue number of the "monthly report": how many months of data exist.
  def self.issue_number
    current
    @issue_number ||= MonthlyReport.months.size
  end

  def self.reset!
    @current = nil
    @issue_number = nil
  end
end
