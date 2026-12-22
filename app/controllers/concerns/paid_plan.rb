# For the pages of the paid plan: they don't exist while it isn't for sale, except for
# people who already have it. The page that presents it may show earlier (Billing.shown?).
module PaidPlan
  extend ActiveSupport::Concern

  private

  def plan_pages_open!
    return if Billing.ready? || (signed_in? && current_user.membership&.subscription_id)
    @path = request.path
    @guesses = []
    @site_guesses = []
    @popular = Site.top.limit(6).pluck(:domain)
    render "errors/not_found", status: :not_found
  end

  def private_page! = response.headers["Cache-Control"] = PageCache::PRIVATE
end
