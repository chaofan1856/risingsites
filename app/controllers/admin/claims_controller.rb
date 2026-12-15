class Admin::ClaimsController < Admin::BaseController
  def index
    @feedback = SiteClaim.includes(:site).where.not(feedback_at: nil).order(feedback_at: :desc).limit(200)
    @verified = SiteClaim.includes(:site).where.not(verified_at: nil).order(verified_at: :desc).limit(100)
  end

  def done
    SiteClaim.find(params[:id]).update!(feedback_done_at: Time.current)
    redirect_to admin_claims_path, status: :see_other
  end
end
