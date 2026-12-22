# Right after someone adds a site: reads its homepage at once, and asks bin/scheduler for the
# slower whole-site check. If this gets lost in a restart, the hourly run does it.
class FirstLookJob < ApplicationJob
  def self.flag = Rails.root.join("storage/scheduler/first-looks.requested")

  def perform(site_id)
    site = Site.find_by(id: site_id) or return
    SiteLookup.refresh(site) if site.crawled_at.nil?
    SiteWatcher.new(site).call unless SiteCheck.where(site_id: site_id).where.not(checked_at: nil).exists?
  ensure
    ask_for_scan if site
  end

  private

  def ask_for_scan
    return WatchRunner.new.first_looks if Rails.env.development? # no scheduler there
    FileUtils.mkdir_p(self.class.flag.dirname)
    FileUtils.touch(self.class.flag)
  rescue SystemCallError => e
    Rails.logger.warn("[watch] no request file (#{e.class}); the hourly run will do it")
  end
end
