module Admin
  module Api
    # 会员收费: the state of the paid plan. Prices, key and switch are the settings group "billing".
    class BillingController < BaseController
      def show
        members = Membership.active
        render json: { settings: Setting.group_values("billing").except("billing.stripe_webhook_secret", "billing.portal_id"),
                       connected: Billing.configured?, ready: Billing.ready?, shown: Billing.shown?, crypto_ready: CryptoBilling.configured?,
                       crypto_webhook: crypto_webhook_url, orders: CryptoOrder.started.includes(:user).order(id: :desc).limit(50).map { |o| order_row(o) }, test_mode: Billing.test_mode?, mail_ready: Setting.mail_ready?,
                       counts: { members: members.count, yearly: members.where(interval: "year").count, crypto: members.where("crypto_until > ?", Time.current).count, cancelling: members.where(cancels: true).count,
                                 past_due: members.where(status: "past_due").count, watched: Watch.distinct.count(:site_id),
                                 radar: PaymentCheck.where.not(checked_at: nil).count, paid_starts: PaidStart.where(created_at: 30.days.ago..).count } }
      end

      # Tries the key, and says what the smallest payment is: a month must not cost less.
      def crypto_check
        client = CryptoBilling.client
        coins = client.coins.map(&:to_s)
        low = coins.map(&:downcase).include?("usdttrc20") ? client.minimum("usdttrc20") : nil
        render json: { coins: coins.size, minimum: low&.to_f&.round(2), too_low: low.present? && low.to_f > Billing.price("month") }
      rescue NowPaymentsClient::Error => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      # Someone looked at a payment by hand: opens the plan (once), and takes it off the to-do list.
      def settle
        order = CryptoOrder.find(params[:id])
        order.credit! if ActiveModel::Type::Boolean.new.cast(params[:open])
        order.update!(review: false)
        render json: order_row(order.reload)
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

      private

      def order_row(o)
        o.slice(:id, :token, :interval, :price, :sandbox, :status, :coin, :paid, :review, :credited_at, :created_at, :payment_id).merge(email: o.user&.email, short: o.short?)
      end
    end
  end
end
