# The paid plan: what it is, paying (on Stripe's page), and managing it (also there).
class MembershipsController < ApplicationController
  include PaidPlan
  rate_limit to: 20, within: 1.hour, by: -> { request.remote_ip }, only: %i[checkout portal done crypto], with: -> { too_many_requests }
  before_action :plan_pages_open!, unless: -> { action_name == "show" && Billing.shown? }
  cache_page :show

  def show
  end

  def checkout
    return redirect_to(login_path(return_to: membership_path), status: :see_other) unless signed_in?
    url = Billing.checkout_url(current_user, interval: params[:interval].to_s, locale: I18n.locale, cancel_url: membership_url,
                                            success_url: "#{membership_done_url}?session_id={CHECKOUT_SESSION_ID}")
    redirect_to url, allow_other_host: true, status: :see_other
  rescue Billing::Error
    redirect_to current_user.reload.member? ? account_path(anchor: "membership") : membership_path, status: :see_other
  rescue StripeClient::Error => e
    unavailable(e)
  end

  def done
    return unless require_login!
    private_page!
    Billing.finish_checkout(current_user, params[:session_id])
    @member = current_user.reload.member?
  rescue StripeClient::Error => e
    Rails.error.report(e, handled: false)
    @member = current_user.member? # the webhook will bring the news
  end

  # The same with cryptocurrency, on NOWPayments' page.
  def crypto
    return redirect_to(login_path(return_to: membership_path), status: :see_other) unless signed_in?
    url = CryptoBilling.checkout_url(current_user, interval: params[:interval].to_s, description: t("member.product")) do |order|
      back = membership_crypto_done_url(order: order.token)
      { ipn_callback_url: crypto_webhook_url(locale: nil), success_url: back, partially_paid_url: back, cancel_url: membership_url }
    end
    redirect_to url, allow_other_host: true, status: :see_other
  rescue CryptoBilling::Error
    redirect_to current_user.reload.member? ? account_path(anchor: "membership") : membership_path, status: :see_other
  rescue NowPaymentsClient::Error, StripeClient::Error => e
    unavailable(e)
  end

  def crypto_done
    return unless require_login!
    private_page!
    @order = current_user.crypto_orders.find_by(token: params[:order].to_s) or return redirect_to(account_path(anchor: "membership"), status: :see_other)
    CryptoBilling.refresh(@order)
    @member = @order.reload.credited?
    render :done
  rescue NowPaymentsClient::Error => e
    Rails.error.report(e, handled: true)
    render :done
  end

  def portal
    return unless require_login!
    membership = current_user.membership
    return redirect_to(membership_path, status: :see_other) unless membership&.customer_id
    redirect_to Billing.portal_url(membership, return_url: account_url(anchor: "membership"), locale: I18n.locale), allow_other_host: true, status: :see_other
  rescue StripeClient::Error => e
    unavailable(e)
  end

  private

  def unavailable(error)
    Rails.error.report(error, handled: false)
    @problem = true
    private_page!
    render :show, status: :service_unavailable
  end
end
