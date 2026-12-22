# For members: sites that just started taking payment, and whether to get them by email.
class PaidStartsController < ApplicationController
  include PaidPlan
  SAMPLE = 3 # what people without the plan see
  before_action { require_login! }
  before_action :plan_pages_open!
  before_action :private_page!

  def index
    @member = current_user.member?
    scope = PaidStart.showable.includes(:site).newest
    @total = scope.where(created_at: 90.days.ago..).count
    if request.format.csv?
      return redirect_to(membership_path, status: :see_other) unless @member
      return send_csv(SitesCsv.paid_starts(scope.where(created_at: 90.days.ago..).limit(SitesCsv::MAX_ROWS)), "risingsites-newly-paid")
    end
    @starts = scope.where(created_at: 90.days.ago..).limit(@member ? 300 : SAMPLE).to_a
  end

  def update
    current_user.membership&.update!(digest: params[:digest] == "1")
    redirect_to paid_starts_path, status: :see_other
  end
end
