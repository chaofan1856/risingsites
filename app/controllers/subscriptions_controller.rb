# Monthly report by email: sign up, confirm (double opt-in), unsubscribe.
# Links from emails open a page with a button rather than acting on GET, because mail
# scanners open links by themselves. The one exception is the one-click unsubscribe POST
# that mail apps send (RFC 8058), which carries no Origin, so it skips that check.
class SubscriptionsController < ApplicationController
  skip_before_action :same_origin_only, only: :unsubscribe
  before_action :load_for_confirm, only: %i[confirm_page confirm]
  before_action :load_for_unsubscribe, only: %i[unsubscribe_page unsubscribe]

  def new
    @month = DataMonth.current
  end

  def create
    @month = DataMonth.current
    # Bots fill in every field, people never see this one.
    return redirect_to(subscribe_sent_path, status: :see_other) if params[:website].present?
    key = ["subscribe", request.remote_ip, Time.current.strftime("%Y%m%d%H")]
    if (Rails.cache.increment(key, 1, expires_in: 1.hour) || 1) > Subscriber::PER_HOUR
      @error = :busy
      return render(:new, status: :too_many_requests)
    end
    unless Subscriber.sign_up(params[:email], I18n.locale.to_s)
      @error = :email
      @email = params[:email].to_s.first(254)
      return render(:new, status: :unprocessable_content)
    end
    # The same answer whether the address was new, pending or already subscribed,
    # so the form can't be used to find out who reads us.
    redirect_to subscribe_sent_path, status: :see_other
  end

  def sent
  end

  def confirm_page
  end

  def confirm
    @sub.confirm! unless @sub.active?
    redirect_to subscribe_done_path, status: :see_other
  end

  def done
  end

  def unsubscribe_page
  end

  def unsubscribe
    @sub.unsubscribe! if @sub.unsubscribed_at.nil?
    return head(:ok) if params["List-Unsubscribe"] == "One-Click"
    redirect_to unsubscribe_done_path, status: :see_other
  end

  def unsubscribed
  end

  private

  def load_for_confirm
    @sub = Subscriber.find_by_token_for(:confirm, params[:token])
    return if @sub
    # Already confirmed (the token is used up) or expired: say so kindly.
    render :invalid, status: :not_found
  end

  def load_for_unsubscribe
    @sub = Subscriber.find_by_token_for(:unsubscribe, params[:token])
    redirect_to(unsubscribe_done_path, status: :see_other) unless @sub
  end
end
