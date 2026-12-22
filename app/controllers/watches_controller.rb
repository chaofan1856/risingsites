# A member's list of sites to be told about, and what changed on them lately.
class WatchesController < ApplicationController
  include PaidPlan
  rate_limit to: 100, within: 1.hour, by: -> { request.remote_ip }, only: %i[create destroy], with: -> { too_many_requests }
  before_action { require_login! }
  before_action :plan_pages_open!
  before_action :private_page!

  def index
    load_list
    @domain = params[:domain].to_s.first(253)
  end

  def create
    return redirect_to(membership_path, status: :see_other) unless current_user.member?
    @domain = params[:domain].to_s.first(253)
    site = Site.visible.find_by(domain: SiteSearch.normalize(@domain))
    return problem(:unknown) unless site
    unless current_user.watches.exists?(site: site)
      return problem(:full) if current_user.watches.count >= Billing::MAX_WATCHES
      current_user.watches.create_or_find_by!(site: site)
    end
    redirect_to watches_path, status: :see_other
  end

  def destroy
    current_user.watches.find_by(id: params[:id])&.destroy!
    redirect_to watches_path, status: :see_other
  end

  private

  def load_list
    @watches = current_user.watches.includes(:site).order(id: :desc).to_a
    ids = @watches.map(&:site_id)
    @checks = SiteCheck.where(site_id: ids).index_by(&:site_id)
    @changes = SiteChange.where(site_id: ids).includes(:site).newest.limit(30).to_a
  end

  def problem(kind)
    @problem = kind
    load_list
    render :index, status: :unprocessable_content
  end
end
