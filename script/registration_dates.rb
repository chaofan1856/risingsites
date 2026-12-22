# Looks up registration dates (RDAP) for sites that don't have one yet, newest entrants first.
# The "new sites" board needs them. Registries rate-limit, so this runs gently.
#   bin/rails runner script/registration_dates.rb
#   SINCE=2026-06-01 LIMIT=1000000 THREADS=6 bin/rails runner script/registration_dates.rb
$stdout.sync = true
since = Date.parse(ENV.fetch("SINCE", (DataMonth.current << 2).iso8601))
limit = Integer(ENV.fetch("LIMIT", 300_000))
threads = Integer(ENV.fetch("THREADS", 6))

jobs = Site.where(registered_on: nil, adult: false).where("first_seen_on >= ?", since).where("latest_rank <= ?", limit)
           .order(:latest_rank).pluck(:id, :domain)
puts "#{jobs.size} sites first seen since #{since} need a registration date"
queue = Queue.new
jobs.each { |j| queue << j }
found = 0
done = 0
lock = Mutex.new
started = Time.now

threads.times.map do
  Thread.new do
    while (job = (queue.pop(true) rescue nil))
      id, domain = job
      date = SiteLookup.registration(domain)
      ActiveRecord::Base.connection_pool.with_connection { Site.where(id: id).update_all(registered_on: date) } if date
      lock.synchronize do
        done += 1
        found += 1 if date
        puts format("%d/%d  found %d  %.0f/min", done, jobs.size, found, done / (Time.now - started) * 60) if (done % 500).zero?
      end
    end
  end
end.each(&:join)

StatsCache.reset!
puts "done: #{found}/#{jobs.size} dates found; new-sites board now has #{Site.newly_listed.count}"
