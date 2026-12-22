# A member's list of sites to be told about, and what changed on them lately.
class WatchesController < ApplicationController
  include PaidPlan
  WAIT = 15.minutes # how long the page of a site just added keeps refreshing itself
  rate_limit to: 100, within: 1.hour, by: -> { request.remote_ip }, only: %i[create destroy], with: -> { too_many_requests }
  before_action { require_login! }
  before_action :plan_pages_open!
  before_action :private_page!

  def index
    if request.format.csv?
      return redirect_to(membership_path, status: :see_other) unless current_user.member?
      return send_csv(SitesCsv.changes(SiteChange.where(site_id: current_user.watches.select(:site_id)).includes(:site).newest.limit(SitesCsv::MAX_ROWS)), "risingsites-changes")
    end
    load_list
    @domain = params[:domain].to_s.first(253)
  end

  def create
    @domain = params[:domain].to_s.first(253)
    # Any public site, listed or not; new ones are looked up like when someone opens their page.
    site = SiteLookup.find_or_create(SiteSearch.normalize(@domain), ip: request.remote_ip)
    return problem(:unknown) if site.nil? || site.adult? || site.spam? || site.hidden?
    # Locked, so that several requests at once can't pass the limit together.
    added = current_user.with_lock do
      if current_user.watches.exists?(site: site) then :already
      elsif current_user.watches.count >= Billing.watch_limit(current_user) then :full
      elsif !Billing.free_site!(current_user, site.id) then :swap
      else current_user.watches.create!(site: site) && :added
      end
    end
    return problem(added) if added.in?(%i[full swap])
    FirstLookJob.perform_later(site.id) if added == :added
    redirect_to watches_path, status: :see_other
  end

  # One site: what it looks like now, its health check, and everything that changed.
  def show
    @watch = current_user.watches.includes(:site).find_by(id: params[:id]) or return redirect_to(watches_path, status: :see_other)
    return redirect_to(membership_path, status: :see_other) unless Billing.open_watches(current_user).include?(@watch)
    @check = SiteCheck.find_by(site_id: @watch.site_id)
    @member = current_user.member?
    @scan = SiteScan.select(SiteScan::LIGHT).find_by(site_id: @watch.site_id)
    if request.format.csv?
      return redirect_to(membership_path, status: :see_other) unless @member
      return send_csv(SitesCsv.problems(@watch.site, @scan), "#{@watch.site.domain}-check")
    end
    @changes = Billing.changes(current_user, [ @watch ]).newest.limit(50).to_a
    @waiting = @watch.created_at > WAIT.ago && (@check&.checked_at.nil? || (@member && @scan&.scanned_at.nil?))
  end

  # Up to five watched sites next to each other.
  VERSUS = 5
  def versus
    @watches = Billing.open_watches(current_user).includes(:site).to_a
    ids = Array(params[:ids]).first(VERSUS).map(&:to_i)
    @picked = @watches.select { |w| w.id.in?(ids) }
    @picked = @watches.first(2) if @picked.size < 2 && ids.empty?
    sites = @picked.map(&:site_id)
    @checks = SiteCheck.where(site_id: sites).index_by(&:site_id)
    @scans = SiteScan.select(SiteScan::LIGHT).where(site_id: sites).index_by(&:site_id)
    @recent = SiteChange.where(site_id: sites, created_at: 30.days.ago..).to_a.group_by(&:site_id)
  end

  # Which alerts to email; without a choice, turns the emails back on after "stop alert emails".
  def update
    if params[:choose]
      kinds = Array(params[:kinds]).map(&:to_s)
      current_user.update!(muted_alerts: SiteChange::ALERTS.keys - kinds)
    else
      current_user.update!(alert_emails: true)
    end
    redirect_to watches_path, status: :see_other
  end

  def destroy
    removed = current_user.with_lock do
      watch = current_user.watches.find_by(id: params[:id])
      watch.nil? || (may_remove?(watch) && watch.destroy!)
    end
    return problem(:swap) unless removed
    redirect_to watches_path, status: :see_other
  end

  private

  # Always, except where it would open the next site of an ended plan's list: that is a change too.
  def may_remove?(watch)
    return true if current_user.member? || Billing.open_watches(current_user).exclude?(watch)
    Billing.free_site!(current_user, watch.site_id) if current_user.free_site_id.nil?
    following = current_user.watches.where.not(id: watch.id).order(:id).first
    following.nil? || Billing.free_site!(current_user, following.site_id)
  end

  def load_list
    @next_swap = Billing.next_swap(current_user)
    @limit = Billing.watch_limit(current_user)
    @watches = current_user.watches.includes(:site).order(id: :desc).to_a
    @open = Billing.open_watches(current_user).to_a
    @checks = SiteCheck.where(site_id: @open.map(&:site_id)).index_by(&:site_id)
    @waiting = @open.any? { |w| w.created_at > WAIT.ago && @checks[w.site_id]&.checked_at.nil? }
    @changes = Billing.changes(current_user, @open).includes(:site).newest.limit(30).to_a
  end

  def problem(kind)
    @problem = kind
    load_list
    render :index, status: :unprocessable_content
  end
end
