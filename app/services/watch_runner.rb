# Runs every hour from bin/scheduler: looks at the watched sites that are due, then sends each
# member one email with everything new. Also picks up renewals Stripe's webhook missed.
class WatchRunner
  THREADS = 4
  NEWS = 14.days # older changes are not emailed any more, e.g. to someone who was away

  def initialize(watcher: ->(site) { SiteWatcher.new(site).call }, log: nil)
    @watcher = watcher
    @log = log
  end

  def call
    renew
    looked = look
    sent = Setting.mail_ready? ? notify : 0
    @log&.call("looked at #{looked} sites, sent #{sent} emails") if looked.positive? || sent.positive?
  end

  # Members only: when a plan ends, the list stays but nothing is checked or sent.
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
    sites = Site.where(id: Watch.where(user: self.class.members).select(:site_id)).select { |s| checks[s.id].nil? || checks[s.id].due? }
    queue = Queue.new
    sites.each { |s| queue << s }
    Array.new([ THREADS, sites.size ].min) do
      Thread.new do
        while (site = (queue.pop(true) rescue nil))
          begin
            ActiveRecord::Base.connection_pool.with_connection { @watcher.call(site) }
          rescue StandardError => e
            @log&.call("#{site.domain}: #{e.class}: #{e.message.first(200)}")
          end
        end
      end
    end.each(&:join)
    sites.size
  end

  def notify
    sent = 0
    self.class.members.includes(:watches).find_each do |user|
      news = user.watches.to_h { |w| [ w, SiteChange.where(site_id: w.site_id).where("id > ?", w.last_change_id).where(created_at: NEWS.ago..).order(:id).to_a ] }.reject { |_, c| c.empty? }
      next if news.empty?
      WatchMailer.changes(user, news.values.flatten).deliver_now
      news.each { |w, changes| w.update_columns(last_change_id: changes.last.id) }
      sent += 1
      sleep 0.1 unless Rails.env.test? # stay under the mail provider's rate limit
    rescue StandardError => e
      @log&.call("email to user #{user.id}: #{e.class}: #{e.message.first(200)}")
    end
    sent
  end
end
