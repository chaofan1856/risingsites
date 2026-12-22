module Admin
  module Api
    # 会员收费: the state of the paid plan. Prices, key and switch are the settings group "billing".
    class BillingController < BaseController
      def show
        members = Membership.subscribed
        render json: { settings: Setting.group_values("billing").except("billing.stripe_webhook_secret", "billing.portal_id"),
                       connected: Billing.configured?, ready: Billing.ready?, shown: Billing.shown?, test_mode: Billing.test_mode?, mail_ready: Setting.mail_ready?,
                       counts: { members: members.count, yearly: members.where(interval: "year").count, cancelling: members.where(cancels: true).count,
                                 past_due: members.where(status: "past_due").count, watched: Watch.distinct.count(:site_id),
                                 radar: PaymentCheck.where.not(checked_at: nil).count, paid_starts: PaidStart.where(created_at: 30.days.ago..).count } }
      end

      def connect
        unless request.base_url.start_with?("https://")
          return render(json: { error: "Stripe 只接受 https 的网址，请在正式网站的后台操作" }, status: :unprocessable_content)
        end
        Billing.connect!(webhook_url: stripe_webhook_url, home_url: root_url)
        StatsCache.drop_pages
        render json: { connected: true }
      rescue StripeClient::Error => e
        render json: { error: e.message }, status: :unprocessable_content
      end
    end
  end
end
