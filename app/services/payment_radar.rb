require "zlib"

# Finds sites that have just started taking payment, for members. Every hour it looks at a
# few hundred homepages, so each site in the pool is seen about once a week. A site counts
# when an earlier look found no payment service and two looks in a row then do.
# The pool comes from the Majestic Million (CC BY 3.0, credited on the page), not from our own
# ranking, some of whose sources don't allow commercial use.
class PaymentRadar
  POOL = 20_000
  BATCH = 160
  THREADS = 4
  EVERY = 6.days
  CONFIRM = 50.minutes

  def initialize(crawl: ->(domain) { HomepageCrawl.new(domain, public_only: true).call }, log: nil)
    @crawl = crawl
    @log = log
  end

  def call
    fill_pool
    due = PaymentCheck.where(pending: true, checked_at: ..CONFIRM.ago).or(PaymentCheck.where(pending: false, checked_at: nil)).or(PaymentCheck.where(checked_at: ..EVERY.ago))
    checks = due.includes(:site).order(pending: :desc).order(Arel.sql("checked_at NULLS FIRST")).limit(BATCH).to_a
    queue = Queue.new
    checks.each { |c| queue << c }
    found = Queue.new
    Array.new([ THREADS, checks.size ].min) do
      Thread.new do
        while (check = (queue.pop(true) rescue nil))
          begin
            result = @crawl.call(check.site.domain)
            ActiveRecord::Base.connection_pool.with_connection { found << check.site.domain if apply(check, result) }
          rescue StandardError => e
            @log&.call("radar #{check.site.domain}: #{e.class}: #{e.message.first(150)}")
          end
        end
      end
    end.each(&:join)
    @log&.call("radar: looked at #{checks.size}, newly paid: #{Array.new(found.size) { found.pop }.join(", ")}") if found.size.positive?
    checks.size
  end

  private

  # True when the site has just started taking payment.
  def apply(check, result)
    return check.update!(checked_at: Time.current, pending: false) && false unless result.status == :ok # tells us nothing either way
    if result.providers.empty?
      check.update!(checked_at: Time.current, free_before: true, pending: false)
      return false
    end
    if check.free_before && !check.pending
      check.update!(checked_at: Time.current, pending: true)
      return false
    end
    started = check.free_before
    PaidStart.transaction do
      PaidStart.create!(site: check.site, providers: result.providers) if started
      check.update!(checked_at: Time.current, free_before: false, pending: false)
    end
    started
  end

  # Once per saved list: adds the sites that are new in it.
  def fill_pool
    file = Dir[FreeLists.dir.join("majestic-*.csv.gz")].max or return
    marker = "payment-radar-pool:#{File.basename(file)}"
    return if PaymentCheck.exists? && Rails.cache.read(marker)
    domains = []
    Zlib::GzipReader.open(file) { |io| io.each_line { |l| domains << l.strip.split(",", 2).last; break if domains.size >= POOL * 3 } }
    ids = domains.each_slice(5_000).flat_map { |s| Site.visible.where(domain: s).pluck(:domain, :id) }.to_h
    pool = domains.filter_map { |d| ids[d] }.first(POOL)
    pool.each_slice(5_000) { |s| PaymentCheck.insert_all(s.map { |id| { site_id: id } }, unique_by: :site_id) }
    Rails.cache.write(marker, true, expires_in: 30.days)
  end
end
