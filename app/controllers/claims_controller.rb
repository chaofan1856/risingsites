# Site owners: prove a site is yours, then fix its name, description, category and country,
# or tell us the figures look wrong. No accounts and no cookies: after the claim starts, the
# private link (/claims/<key>) is the only way back in, so the owner is asked to bookmark it.
class ClaimsController < ApplicationController
  before_action :load_site, only: %i[new create]
  before_action :load_claim, only: %i[show verify update feedback]
  before_action :require_verified, only: %i[update feedback]

  def new
  end

  def create
    key = ["claims", request.remote_ip, Time.current.strftime("%Y%m%d%H")]
    count = Rails.cache.increment(key, 1, expires_in: 1.hour) || 1
    return redirect_to(new_claim_path(id: @site.domain, busy: 1), status: :see_other) if count > SiteClaim::PER_HOUR
    _claim, secret = SiteClaim.start(@site)
    redirect_to claim_path(key: secret, fresh: 1), status: :see_other
  end

  def show
    @site = @claim.site
    @countries = I18n.t("countries").map { |code, name| [name, code.to_s] }.sort_by(&:first)
  end

  def verify
    unless @claim.verified?
      method = ClaimVerifier.new(@claim).call
      return redirect_to(claim_path(key: params[:key], checked: "fail"), status: :see_other) unless method
      @claim.update!(verified_by: method, verified_at: Time.current)
    end
    redirect_to claim_path(key: params[:key], checked: "ok"), status: :see_other
  end

  def update
    site = @claim.site
    attrs = params.require(:site).permit(:name, :description, :category, :country).to_h.transform_values { |v| v.to_s.squish }
    attrs["name"] = attrs["name"].presence&.first(60)
    attrs["description"] = attrs["description"].presence&.first(200)
    attrs["category"] = attrs["category"].presence_in(Site::CATEGORIES) || site.category
    attrs["country"] = attrs["country"].presence_in(I18n.t("countries").keys.map(&:to_s)) || site.country
    text = [attrs["name"], attrs["description"]].compact.join(" ")
    # Proof of ownership makes the site a real one; what it says can still make it gambling.
    site.update!(attrs.merge(claimed_at: Time.current, listed: true, spam: SiteClassifier.gambling?(site.domain, text)))
    redirect_to claim_path(key: params[:key], saved: 1), status: :see_other
  end

  def feedback
    note = params[:feedback].to_s.strip.first(2000)
    if note.present?
      @claim.update!(feedback: note, feedback_at: Time.current, feedback_done_at: nil) # back on the admin's to-do list
      AdminMailer.owner_feedback(@claim).deliver_later if Setting.get("mail.notify_to").present?
    end
    redirect_to claim_path(key: params[:key], sent: 1, anchor: "feedback"), status: :see_other
  end

  private

  def load_site
    @site = Site.find_by(domain: SiteSearch.normalize(params[:id]))
    head(:not_found) if @site.nil? || @site.adult?
  end

  def load_claim
    @claim = SiteClaim.find_by_key(params[:key])
    render("claims/missing", status: :not_found) unless @claim
  end

  def require_verified
    redirect_to(claim_path(key: params[:key]), status: :see_other) unless @claim.verified?
  end
end
