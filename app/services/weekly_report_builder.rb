# Compares the list of `week` with the one seven days earlier and stores the outcome as a
# WeeklyReport. Same rules as the monthly report: only listed sites are shown, movers need a
# real name and description, and the head of the list (which barely moves) is left out. Sites
# past MAX_RANK in either week are left out too: down there a rank jumps around, and a site
# coming from nowhere shows a rise of thousands of percent. ReportQuality has the last word.
class WeeklyReportBuilder
  MAX_RANK = 100_000
  MILESTONE = 10_000 # "newly in the top 10,000"
  CANDIDATES = 100
  KEEP = 15          # a few spare, in case some get hidden later

  def initialize(week, source: TrancoList.method(:path_for))
    @week = week
    @prev = week - 7
    @source = source
  end

  def call
    files = { "weekly_then" => @source.call(@prev), "weekly_now" => @source.call(@week) }
    data = ActiveRecord::Base.transaction do
      files.each { |table, path| load_list(table, path) }
      figures
    end
    report = WeeklyReport.find_or_initialize_by(week: @week)
    report.update!(prev_week: @prev, data: data)
    report
  end

  private

  def conn = ActiveRecord::Base.connection

  # Temporary tables, gone when the transaction ends.
  def load_list(table, path)
    conn.execute("DROP TABLE IF EXISTS pg_temp.#{table}")
    conn.execute("CREATE TEMP TABLE #{table} (domain text PRIMARY KEY, rank integer NOT NULL, visits bigint NOT NULL) ON COMMIT DROP")
    seen = Set.new
    conn.raw_connection.copy_data("COPY #{table} (domain, rank, visits) FROM STDIN") do
      File.foreach(path) do |line|
        rank, domain = line.strip.split(",", 2)
        domain = domain.to_s.downcase
        next unless domain.match?(/\A[^\s\\]+\z/) && rank.to_i.positive? && seen.add?(domain)
        conn.raw_connection.put_copy_data("#{domain}\t#{rank.to_i}\t#{TrafficEstimate.visits(rank.to_i)}\n")
      end
    end
    conn.execute("ANALYZE #{table}")
  end

  FROM = "FROM weekly_now a JOIN sites s ON s.domain = a.domain JOIN weekly_then b ON b.domain = a.domain".freeze

  def figures
    listed = MonthlyReport::LISTED
    movers = "#{MonthlyReport::BOARD} AND a.rank > #{MonthlyReport::HEAD_RANK}"
    { rules: WeeklyReport::RULES, stats: stats,
      risers: list("#{movers} AND a.rank <= #{MAX_RANK} AND b.rank <= #{MAX_RANK} AND a.visits > b.visits", "a.visits::float / b.visits DESC"),
      entered: list("#{MonthlyReport::BOARD} AND a.rank <= #{MILESTONE} AND b.rank BETWEEN #{MILESTONE + 1} AND #{MAX_RANK}", "a.rank"),
      fallers: list("#{movers} AND a.rank <= #{MAX_RANK} AND b.rank <= #{MAX_RANK} AND a.visits < b.visits", "a.visits::float / b.visits"),
      categories: categories(listed) }
  end

  def stats
    conn.select_one(<<~SQL)
      SELECT count(*) AS sites, count(*) FILTER (WHERE b.rank IS NULL) AS newcomers,
             count(*) FILTER (WHERE a.rank < b.rank) AS up, count(*) FILTER (WHERE a.rank > b.rank) AS down
      FROM weekly_now a LEFT JOIN weekly_then b ON b.domain = a.domain
    SQL
  end

  def list(where, order)
    rows = conn.select_rows("SELECT s.id, a.rank, a.visits, b.rank, b.visits #{FROM} WHERE #{where} ORDER BY #{order}, a.rank LIMIT #{CANDIDATES}")
    sites = Site.where(id: rows.map(&:first)).index_by(&:id)
    rows.select { |id, *| ReportQuality.ok?(sites[id]) }.uniq { |id, *| ReportQuality.label(sites[id]) }.first(KEEP)
  end

  def categories(listed)
    conn.select_all(<<~SQL).map { |r| { key: r["category"], count: r["count"], growth: (r["now"].to_f / r["before"].to_f - 1).round(4) } }.sort_by { |c| -c[:growth] }
      SELECT s.category, count(*) AS count, sum(a.visits) AS now, sum(b.visits) AS before
      #{FROM} WHERE #{listed} AND s.category IS NOT NULL AND s.category <> 'other'
      GROUP BY s.category HAVING count(*) >= 10
    SQL
  end
end
