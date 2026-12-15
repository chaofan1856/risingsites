# Loads monthly ranks for every domain in the latest Tranco list (top 1M).
#   bin/rails runner script/import_tranco.rb
#
# Reads storage/tranco/YYYY-MM.csv (rank,domain), one file per month, and the
# hand-checked site list in db/data/sites.json (domain => name, category, description, country).
#
# - Sites are upserted by domain, so ids, crawl results and lookups survive re-imports.
# - New domains start unlisted: they appear in boards and search once the homepage crawl
#   (script/crawl_homepages.rb) confirms a real website. Any domain can still be opened directly.
# - monthly_ranks is rebuilt from the files with COPY.
# - Visits are estimated from rank with TrafficEstimate.
require "json"

dir = Rails.root.join(ENV.fetch("TRANCO_DIR", "storage/tranco"))
files = Dir[dir.join("*.csv")].sort
abort "No Tranco files in #{dir}" if files.empty?
months = files.map { |f| Date.strptime(File.basename(f, ".csv"), "%Y-%m") }
latest = months.last
conn = ActiveRecord::Base.connection
raw = conn.raw_connection
t0 = Time.now
log = ->(msg) { puts format("[%6.1fs] %s", Time.now - t0, msg) }

# Visits for every rank, computed once (ranks repeat across months).
MAX_RANK = 1_000_000
visits_for = Array.new(MAX_RANK + 1) { |r| r.zero? ? 0 : TrafficEstimate.visits(r) }
visit = ->(r) { r <= MAX_RANK ? visits_for[r] : TrafficEstimate.visits(r) }

# Domains hidden as adult before any crawl (PostgreSQL regex). The crawl adds more.
ADULT_SQL = "porn|xvideo|xnxx|xhamster|hentai|redtube|youporn|brazzers|onlyfans|chaturbate|stripchat|camsoda|livejasmin|" \
            "bongacams|xxx|nude|fuck|milf|escort|erotic|fetish|rule34|spankbang|eporner|tnaflix|motherless|myfreecams|" \
            "javhd|javmost|missav|(^|[^s])sex"

# 1. Upsert every domain of the latest month.
conn.execute("CREATE TEMP TABLE IF NOT EXISTS tranco_latest (domain text PRIMARY KEY, rank integer)")
conn.execute("TRUNCATE tranco_latest")
raw.copy_data("COPY tranco_latest (domain, rank) FROM STDIN") do
  seen = {}
  File.foreach(files.last) do |line|
    r, d = line.strip.split(",", 2)
    d = d.to_s.downcase
    next if d.empty? || seen[d]
    seen[d] = true
    raw.put_copy_data("#{d}\t#{r.to_i}\n")
  end
end
log.("latest list: #{conn.select_value("SELECT count(*) FROM tranco_latest")} domains")

conn.execute(<<~SQL)
  INSERT INTO sites (domain, tld, category, listed, adult, created_at, updated_at)
  SELECT domain, regexp_replace(domain, '^.*\\.', ''), 'other', FALSE, domain ~ '#{ADULT_SQL}', now(), now()
  FROM tranco_latest
  ON CONFLICT (domain) DO NOTHING
SQL
log.("sites: #{Site.count}")

# 2. Rebuild monthly_ranks from every file.
ids = Site.pluck(:domain, :id).to_h
conn.execute("TRUNCATE monthly_ranks RESTART IDENTITY")
%w[index_monthly_ranks_on_month index_monthly_ranks_on_site_id].each { |i| conn.execute("DROP INDEX IF EXISTS #{i}") }
files.zip(months).each do |f, month|
  m = month.iso8601
  seen = {}
  raw.copy_data("COPY monthly_ranks (site_id, month, rank, visits) FROM STDIN") do
    File.foreach(f) do |line|
      r, d = line.strip.split(",", 2)
      id = ids[d.to_s.downcase] or next
      next if seen[id]
      seen[id] = true
      r = r.to_i
      raw.put_copy_data("#{id}\t#{m}\t#{r}\t#{visit.(r)}\n")
    end
  end
  log.("#{month.strftime("%Y-%m")}: #{seen.size} ranks")
end
conn.execute("CREATE INDEX index_monthly_ranks_on_month ON monthly_ranks (month)")
conn.execute("ANALYZE monthly_ranks")
log.("monthly_ranks: #{MonthlyRank.count}")

# 3. Latest figures on each site.
conn.execute(<<~SQL)
  UPDATE sites s SET latest_rank = NULL, latest_visits = NULL, growth_3m = NULL, growth_12m = NULL
  WHERE latest_rank IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM monthly_ranks m WHERE m.site_id = s.id AND m.month = '#{latest.iso8601}')
SQL
conn.execute(<<~SQL)
  UPDATE sites s SET latest_rank = a.rank, latest_visits = a.visits,
         growth_3m = CASE WHEN b.visits > 0 THEN round((a.visits::numeric / b.visits - 1), 4) END,
         growth_12m = CASE WHEN y.visits > 0 THEN round((a.visits::numeric / y.visits - 1), 4) END,
         first_seen_on = f.first, updated_at = now()
  FROM monthly_ranks a
  LEFT JOIN monthly_ranks b ON b.site_id = a.site_id AND b.month = '#{(latest << 3).iso8601}'
  LEFT JOIN monthly_ranks y ON y.site_id = a.site_id AND y.month = '#{(latest << 12).iso8601}'
  JOIN (SELECT site_id, min(month) AS first FROM monthly_ranks GROUP BY site_id) f ON f.site_id = a.site_id
  WHERE a.month = '#{latest.iso8601}' AND s.id = a.site_id
SQL
log.("latest figures updated")

# 4. Hand-checked sites keep their names, categories and countries, and are listed.
meta = JSON.parse(File.read(Rails.root.join("db/data/sites.json")))
Site.transaction do
  meta.each do |domain, m|
    Site.where(domain: domain).update_all(
      name: m["name"], description: m["description"], country: m["country"], listed: true, adult: false,
      category: m["category"].presence_in(Site::CATEGORIES) || "other"
    )
  end
end
log.("hand-checked: #{meta.size}")

conn.execute("ANALYZE sites")
DataMonth.reset!
Rails.cache.clear
log.("done: #{Site.count} sites, #{Site.where.not(latest_rank: nil).count} ranked, #{Site.visible.count} listed")
