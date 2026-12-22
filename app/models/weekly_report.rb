# One weekly issue: what moved between two Tranco lists seven days apart. Only the outcome is
# kept (WeeklyReportBuilder), not a million ranks a week. A list averages 30 days of data, so
# a week's change is a smoothed one; the page says so.
class WeeklyReport < ApplicationRecord
  # Raise this when the rules for the lists change: the newest issue is then made again.
  RULES = 2
  LISTS = %w[risers entered fallers].freeze

  validates :week, presence: true, uniqueness: true
  validates :prev_week, presence: true

  scope :newest, -> { order(week: :desc) }

  def self.for_param(param)
    date = Date.strptime(param.to_s, "%Y-%m-%d") rescue nil
    date && find_by(week: date)
  end

  def self.made?(week) = where(week: week).pick(Arel.sql("data->>'rules'")).to_i >= RULES

  def to_param = week.iso8601
  def stats = data.fetch("stats", {}).symbolize_keys

  LISTS.each { |name| define_method(name) { |n = 10| entries(name).first(n) } }

  # [{ key:, count:, growth: }], best first.
  def categories = data.fetch("categories", []).map(&:symbolize_keys)

  def previous_issue = self.class.where(week: ...week).newest.first
  def next_issue = self.class.where("week > ?", week).order(:week).first

  private

  # Sites are loaded fresh: new names show, and a site hidden since is left out.
  def entries(name)
    rows = data.fetch(name, [])
    @sites ||= Site.visible.where(id: LISTS.flat_map { |l| data.fetch(l, []).map(&:first) }.uniq).index_by(&:id)
    rows.filter_map do |id, rank, visits, prev_rank, prev_visits|
      site = @sites[id] or next
      MonthlyReport::Entry.new(site: site, rank: rank, visits: visits, prev_rank: prev_rank, prev_visits: prev_visits)
    end
  end
end
