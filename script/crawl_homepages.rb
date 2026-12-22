# Reads homepages (robots.txt first) and fills in name, description, language, country,
# category, payment services, adult flag and whether the domain is a real website.
#   bin/rails runner script/crawl_homepages.rb            # top 100,000 not crawled in 25 days
#   LIMIT=1000000 THREADS=96 bin/rails runner script/crawl_homepages.rb
#   MISSING=1 bin/rails runner script/crawl_homepages.rb  # listed sites with no description or a
#                                                        # placeholder name, however recently crawled
# Safe to stop and restart: finished sites are skipped.
$stdout.sync = true
limit = Integer(ENV.fetch("LIMIT", 100_000))
threads = Integer(ENV.fetch("THREADS", 64))
fresh = 25.days.ago
hand_checked = JSON.parse(File.read(Rails.root.join("db/data/sites.json"))).keys.to_set

jobs = if ENV["MISSING"]
  Site.visible.where("translate(coalesce(sites.description, ''), #{Site::BLANKS}, '') = '' OR btrim(sites.name) ~* '^(#{Site::JUNK_NAME})$'")
      .where(claimed_at: nil).order(:latest_rank).pluck(:id, :domain)
else
  Site.where("latest_rank <= ?", limit).where("crawled_at IS NULL OR crawled_at < ?", fresh).order(:latest_rank).pluck(:id, :domain)
end
total = jobs.size
puts "#{total} sites to crawl with #{threads} threads"
queue = Queue.new
jobs.each { |job| queue << job }
stats = Hash.new(0)
lock = Mutex.new
started = Time.now

report = lambda do
  done = stats.values_at(:ok, :blocked, :unreachable, :not_html, :error).sum
  return unless (done % 1000).zero?
  rate = done / (Time.now - started)
  puts format("%d/%d  %.0f/min  eta %.0f min  %s", done, total, rate * 60, (total - done) / rate / 60, stats.to_h)
end

threads.times.map do
  Thread.new do
    while (job = (queue.pop(true) rescue nil))
      id, domain = job
      begin
        result = HomepageCrawl.new(domain).call # network only; no database connection held
        ActiveRecord::Base.connection_pool.with_connection { Site.find(id).apply_crawl!(result, keep_listed: hand_checked.include?(domain)) }
        lock.synchronize do
          stats[result.status] += 1
          stats[:listed] += 1 if result.listed
          stats[:monetized] += 1 if result.providers.any?
          report.call
        end
      rescue StandardError => e
        lock.synchronize { stats[:error] += 1; warn "#{domain}: #{e.class} #{e.message[0, 120]}"; report.call }
      end
    end
  end
end.each(&:join)

StatsCache.reset!
puts "done in #{((Time.now - started) / 60).round(1)} min: #{stats.to_h}"
puts "listed now: #{Site.visible.count}, monetized: #{Site.monetized.count}"
