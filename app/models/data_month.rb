# The month the latest list describes (the first day of that month).
module DataMonth
  def self.current
    @current ||= MonthlyRank.maximum(:month) || Date.current.beginning_of_month.prev_month
  end

  # Issue number of the "monthly report": how many months of data exist.
  def self.issue_number
    @issue_number ||= MonthlyReport.months.size
  end

  def self.reset!
    @current = nil
    @issue_number = nil
  end
end
