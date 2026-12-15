class Admin::SubscribersController < Admin::BaseController
  def index
    @q = params[:q].to_s.strip.downcase
    @subs = Subscriber.order(created_at: :desc)
    @subs = @subs.where("email LIKE ?", "%#{Subscriber.sanitize_sql_like(@q)}%") if @q.present?
    @subs = @subs.limit(200)
    @by_locale = Subscriber.active.group(:locale).count
  end

  # For "please delete my address" requests: removes the row entirely.
  def destroy
    Subscriber.find(params[:id]).destroy!
    redirect_to admin_subscribers_path, status: :see_other
  end
end
