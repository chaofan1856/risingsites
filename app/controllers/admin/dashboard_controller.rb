class Admin::DashboardController < Admin::BaseController
  def index
    @month = DataMonth.current
    @sites = {
      ranked: Site.where.not(latest_rank: nil).count, visible: Site.visible.count,
      hidden: Site.where(hidden: true).count, spam: Site.where(spam: true).count, adult: Site.where(adult: true).count,
      other: Site.visible.where(category: "other").count, reviewed: Site.where.not(reviewed_at: nil).count,
      crawled: Site.where.not(crawled_at: nil).count, last_crawl: Site.maximum(:crawled_at)
    }
    @claims = { started: SiteClaim.count, verified: SiteClaim.where.not(verified_at: nil).count,
                claimed_sites: Site.where.not(claimed_at: nil).count,
                feedback_open: SiteClaim.where.not(feedback_at: nil).where("feedback_done_at IS NULL OR feedback_done_at < feedback_at").count }
    @subs = { active: Subscriber.active.count, pending: Subscriber.where(confirmed_at: nil, unsubscribed_at: nil).count,
              left: Subscriber.where.not(unsubscribed_at: nil).count, sent_this_month: Subscriber.where(last_sent_month: @month).count }
    @recent_claims = Site.where.not(claimed_at: nil).order(claimed_at: :desc).limit(8)
  end
end
