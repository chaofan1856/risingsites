# The "stop alert emails" link in WatchMailer's emails. The page has a button rather than
# acting on GET, because mail scanners open links by themselves; the one-click POST from mail
# apps (RFC 8058) carries no Origin, so it skips that check.
class AlertStopsController < ApplicationController
  skip_before_action :same_origin_only, only: :create
  before_action do
    response.headers["Cache-Control"] = PageCache::PRIVATE
    @user = User.find_by_token_for(:stop_alerts, params[:token]) or redirect_to_not_found
  end

  def show = nil

  def create
    @user.update!(alert_emails: false)
    params["List-Unsubscribe"] == "One-Click" ? head(:ok) : render(:show)
  end

  private

  def redirect_to_not_found = render("subscriptions/invalid", status: :not_found)
end
