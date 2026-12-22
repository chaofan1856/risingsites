# Runs every hour from bin/scheduler: looks at the watched sites that are due, then sends each
# member one email with everything new. Also picks up renewals Stripe's webhook missed.
class WatchRunner
  THREADS = 4
  SCANS = 12 # whole-site checks per hour
  NEWS = 14.days # older changes are not emailed any more, e.g. to someone who was away

  def initialize(watcher: ->(site) { SiteWatcher.new(site).call }, scanner: ->(site) { SiteScanner.new(site).call }, log: nil)
    @watcher = watcher
    @scanner = scanner
    @log = log
  end

  def call
    renew
    looked = look
    scan
    sent = Setting.mail_ready? ? notify + digest : 0
    @log&.call("looked at #{looked} sites, sent #{sent} emails") if looked.positive? || sent.positive?
  end

  # For sites just added (FirstLookJob): only those never looked at, and no emails.
  def first_looks
    seen = SiteCheck.where.not(checked_at: nil).select(:site_id)
    each_in_threads(Site.where(id: self.class.active_watches.select(:site_id)).where.not(id: seen).limit(50).to_a, @watcher)
    scan(only_new: true)
  end

  # The watches that count: all of a member's, and the first one of anyone else (while the
  # plan is for sale). When a plan ends the list stays, but only its first site is looked at.
  def self.active_watches
    all = Watch.where(user: members)
    return all unless Billing.ready?
    all.or(Watch.where("watches.id IN (SELECT id FROM (SELECT id, row_number() OVER (PARTITION BY user_id ORDER BY id) AS n FROM watches) w WHERE n <= ?)", Billing::FREE_WATCHES))
  end

  def self.members = User.joins(:membership).merge(Membership.subscribed).where("memberships.paid_until IS NULL OR memberships.paid_until > ?", Membership::GRACE.ago)

  private

  def renew
    return unless Billing.configured?
    Membership.subscribed.where(paid_until: ..Time.current).where("synced_at IS NULL OR synced_at < ?", 6.hours.ago).find_each do |m|
      Billing.sync(m.subscription_id)
    rescue StripeClient::Error => e
      m.update!(status: "canceled") if e.missing? # e.g. made with test keys, before going live
      @log&.call("membership #{m.id}: #{e.message}")
    end
  end

  def look
    checks = SiteCheck.all.index_by(&:site_id)
    sites = Site.where(id: self.class.active_watches.select(:site_id)).select { |s| checks[s.id].nil? || checks[s.id].due? }
    each_in_threads(sites, @watcher)
    sites.size
  end

  # Members' sites as a whole, once a week each (SiteScanner), the longest waiting first.
  def scan(only_new: false)
    due = Site.where(id: Watch.where(user: self.class.members).select(:site_id)).left_joins(:site_scan)
              .where("site_scans.scanned_at IS NULL OR site_scans.scanned_at < ?", only_new ? Time.at(0) : SiteScanner::EVERY.ago).order(Arel.sql("site_scans.scanned_at NULLS FIRST")).limit(SCANS)
    each_in_threads(due.to_a, @scanner)
  end

  def each_in_threads(sites, work)
    queue = Queue.new
    sites.each { |s| queue << s }
    Array.new([ THREADS, sites.size ].min) do
      Thread.new do
        while (site = (queue.pop(true) rescue nil))
          begin
            ActiveRecord::Base.connection_pool.with_connection { work.call(site) }
          rescue StandardError => e
            @log&.call("#{site.domain}: #{e.class}: #{e.message.first(200)}")
          end
        end
      end
    end.each(&:join)
  end

  def notify
    sent = 0
    self.class.active_watches.group_by(&:user_id).each do |user_id, watches|
      user = User.find(user_id)
      next unless user.alert_emails
      news = watches.to_h { |w| [ w, SiteChange.where(site_id: w.site_id).where("id > ?", w.last_change_id).where(created_at: NEWS.ago..).order(:id).to_a ] }.reject { |_, c| c.empty? }
      next if news.empty?
      muted = SiteChange::ALERTS.values_at(*user.muted_alerts).compact.flatten
      wanted = news.values.flatten.reject { |c| c.kind.in?(muted) }
      WatchMailer.changes(user, wanted).deliver_now if wanted.any?
      news.each { |w, changes| w.update_columns(last_change_id: changes.last.id) }
      next if wanted.empty?
      sent += 1
      sleep 0.1 unless Rails.env.test? # stay under the mail provider's rate limit
    rescue StandardError => e
      @log&.call("email to user #{user_id}: #{e.class}: #{e.message.first(200)}")
    end
    sent
  end

  # Once a week: the sites that just started taking payment, to members who want it.
  def digest
    monday = Time.now.utc.to_date.beginning_of_week
    starts = PaidStart.showable.where(created_at: 7.days.before(monday)...monday).includes(:site).newest.limit(WatchMailer::MAX).to_a
    return 0 if starts.empty?
    sent = 0
    Membership.where(user: self.class.members.where(alert_emails: true), digest: true).where("digest_sent_on IS NULL OR digest_sent_on < ?", monday).includes(:user).find_each do |m|
      WatchMailer.paid_starts(m.user, starts).deliver_now
      m.update_columns(digest_sent_on: monday)
      sent += 1
      sleep 0.1 unless Rails.env.test?
    rescue StandardError => e
      @log&.call("digest to user #{m.user_id}: #{e.class}: #{e.message.first(200)}")
    end
    sent
  end
end
