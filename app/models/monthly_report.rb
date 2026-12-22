# One monthly issue: what moved between a month and the month before it.
# Everything is computed in SQL (a month holds up to a million ranks) and cached until
# the data changes. Lists only show listed sites; the counts cover every ranked site.
class MonthlyReport
  Entry = Struct.new(:site, :rank, :visits, :prev_rank, :prev_visits, keyword_init: true) do
    def growth = prev_visits.to_i.positive? ? visits.to_f / prev_visits - 1 : nil
    def rank_delta = prev_rank && prev_rank - rank
  end

  RECENT = 3 # months whose figures follow edits in the console
  HEAD_RANK = 1_000 # head sites barely move in percent; same rule as the growth board
  # Same rule as Site.visible, for the "s" alias used below.
  LISTED = Site::VISIBLE_SQL.gsub("sites.", "s.").freeze
  # Movers and newcomers also need a real name and description, like the boards.
  BOARD = "#{LISTED} AND #{Site::BOARD_READY_SQL.gsub("sites.", "s.")}".freeze

  attr_reader :month, :prev_month

  def self.cached(*key, &block) = StatsCache.fetch("monthly-report", DataMonth.current, *key, &block)

  def self.months = cached(:months) { MonthlyRank.distinct.order(month: :desc).pluck(:month) }

  def self.find(param)
    m = Date.strptime(param.to_s, "%Y-%m") rescue nil
    m && months.include?(m) ? new(m) : nil
  end

  # Light per-month figures for the archive.
  def self.summaries
    cached(:summaries) do
      counts = MonthlyRank.group(:month).count
      new_by_month = Site.where(adult: false).where.not(first_seen_on: nil).group(:first_seen_on).count
      leaders = MonthlyRank.find_by_sql(<<~SQL).index_by(&:month)
        SELECT DISTINCT ON (a.month) a.month, s.domain, a.visits::float / b.visits - 1 AS growth
        FROM monthly_ranks a
        JOIN monthly_ranks b ON b.site_id = a.site_id AND b.month = (a.month - INTERVAL '1 month')::date
        JOIN sites s ON s.id = a.site_id
        WHERE #{BOARD} AND a.rank > #{HEAD_RANK} AND b.visits > 0
        ORDER BY a.month, growth DESC
      SQL
      list = counts.keys.sort
      list.each_with_index.map do |m, i|
        l = leaders[m]
        { month: m, issue: i + 1, sites: counts[m], newcomers: i.zero? ? nil : new_by_month[m].to_i,
          leader: l&.domain, leader_growth: l&.growth }
      end.reverse
    end
  end

  def initialize(month)
    @month = month
    @prev_month = self.class.months.include?(month.prev_month) ? month.prev_month : nil
  end

  def issue = self.class.months.count { |m| m <= month }
  def first_issue? = prev_month.nil?
  def next_month = self.class.months.select { |m| m > month }.min
  def previous_month = self.class.months.select { |m| m < month }.max

  def stats
    cached(:stats) do
      row = ActiveRecord::Base.connection.select_one(<<~SQL)
        SELECT count(*) AS sites,
               count(*) FILTER (WHERE s.first_seen_on = '#{month.iso8601}') AS newcomers,
               count(*) FILTER (WHERE b.visits IS NOT NULL AND a.visits > b.visits) AS up,
               count(*) FILTER (WHERE b.visits IS NOT NULL AND a.visits < b.visits) AS down,
               coalesce(sum(a.visits), 0) AS visits
        #{from_sql}
      SQL
      { sites: row["sites"].to_i, newcomers: first_issue? ? nil : row["newcomers"].to_i,
        up: row["up"].to_i, down: row["down"].to_i, visits: row["visits"].to_i }
    end
  end

  def risers(n = 10) = entries(:risers, n, "#{BOARD} AND a.rank > #{HEAD_RANK} AND b.visits > 0 AND a.visits > b.visits", "a.visits::float / b.visits DESC")
  def fallers(n = 5) = entries(:fallers, n, "#{BOARD} AND a.rank > #{HEAD_RANK} AND b.visits > 0 AND a.visits < b.visits", "a.visits::float / b.visits ASC")
  def newcomers(n = 10) = first_issue? ? [] : entries(:newcomers, n, "#{BOARD} AND s.first_seen_on = '#{month.iso8601}'", "a.rank")
  def top(n = 10) = entries(:top, n, LISTED, "a.rank")

  def categories
    rows = cached(:categories) do
      ActiveRecord::Base.connection.select_all(<<~SQL).to_a
        SELECT s.category, count(*) AS count, sum(a.visits) AS now, sum(b.visits) AS before,
               (array_agg(a.site_id ORDER BY a.visits::float / b.visits DESC) FILTER (WHERE a.visits > b.visits AND #{Site::BOARD_READY_SQL.gsub("sites.", "s.")}))[1] AS leader_id
        #{from_sql} AND #{LISTED} AND b.visits > 0 AND s.category IS NOT NULL
        GROUP BY s.category
      SQL
    end
    leaders = load_entries(rows.filter_map { |r| r["leader_id"] }).index_by { |e| e.site.id }
    rows.map do |r|
      before = r["before"].to_i
      { key: r["category"], count: r["count"].to_i, growth: before.positive? ? r["now"].to_f / before - 1 : nil,
        leader: leaders[r["leader_id"]] }
    end.sort_by { |c| -(c[:growth] || -9) }
  end

  # Three to five plain-language points for the top of the issue, picked from the figures
  # above. Each is [locale key under monthly.hl, interpolation values]; the view words them.
  def highlights
    return [] if first_issue?
    list = []
    st = stats
    moved = st[:up] + st[:down]
    list << [:mood_up, { p: (st[:up] * 100.0 / moved).round }] if moved.positive? && st[:up] >= st[:down]
    list << [:mood_down, { p: (st[:down] * 100.0 / moved).round }] if moved.positive? && st[:up] < st[:down]
    cats = categories.select { |c| c[:growth] && c[:count] >= 10 }
    if cats.size >= 2
      list << [:cat_best, { cat: cats.first[:key], g: cats.first[:growth] }] if cats.first[:growth].positive?
      list << [:cat_worst, { cat: cats.last[:key], g: cats.last[:growth] }] if cats.last[:growth].negative?
    end
    # The top 10 here is of listed sites, so compare with last month's listed top 10, not rank 10.
    before = entries(:prev_top, 10, "#{LISTED} AND b.rank IS NOT NULL", "b.rank").map { |e| e.site.id }
    entered = top(10).select { |e| e.prev_rank && before.exclude?(e.site.id) }
    list << [:top10_in, { domains: entered.map { |e| e.site.domain } }] if entered.any?
    if (fresh = newcomers(1).first)
      list << [:newcomer, { domain: fresh.site.domain, rank: fresh.rank, count: st[:newcomers] }]
    end
    list.first(5)
  end

  # Six months of visits ending this month, for sparklines.
  def trail(entries_list)
    ids = entries_list.map { |e| e.site.id }
    MonthlyRank.where(site_id: ids, month: (month << 5)..month).order(:month)
      .pluck(:site_id, :visits).group_by(&:first).transform_values { |r| r.map(&:last) }
  end

  def to_param = month.strftime("%Y-%m")

  private

  # Past months don't change, so their figures are kept until the next import, through edits
  # in the console too (a site hidden since is left out when the list is loaded).
  def cached(*key, &block)
    return self.class.cached(month, *key, &block) if month >= (DataMonth.current << (RECENT - 1))
    Rails.cache.fetch([ "monthly-archive", DataMonth.current, month, *key ], expires_in: DataMonth::STATS_TTL, &block)
  end

  def from_sql
    prev = prev_month ? "'#{prev_month.iso8601}'" : "NULL"
    <<~SQL
      FROM monthly_ranks a
      JOIN sites s ON s.id = a.site_id
      LEFT JOIN monthly_ranks b ON b.site_id = a.site_id AND b.month = #{prev}
      WHERE a.month = '#{month.iso8601}' AND s.adult = FALSE
    SQL
  end

  # The ids are cached; the sites are loaded fresh so names and crawl results stay current.
  def entries(key, n, where, order)
    ids = cached(key, n) do
      ActiveRecord::Base.connection.select_values("SELECT a.site_id #{from_sql} AND #{where} ORDER BY #{order} LIMIT #{n.to_i}")
    end
    load_entries(ids)
  end

  def load_entries(ids)
    return [] if ids.empty?
    sites = Site.visible.where(id: ids).index_by(&:id) # hidden since: gone at once
    ranks = MonthlyRank.where(site_id: ids, month: [month, prev_month].compact).pluck(:site_id, :month, :rank, :visits)
                       .group_by(&:first)
    ids.filter_map do |id|
      next unless (site = sites[id])
      rows = ranks[id].to_a.index_by { |r| r[1] }
      now, before = rows[month], rows[prev_month]
      next unless now
      Entry.new(site: site, rank: now[2], visits: now[3], prev_rank: before&.dig(2), prev_visits: before&.dig(3))
    end
  end
end
