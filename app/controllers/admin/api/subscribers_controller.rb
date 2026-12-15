module Admin
  module Api
    # Monthly report subscribers, and sending the month's issue.
    class SubscribersController < BaseController
      STATUSES = {
        "active" => -> { Subscriber.active }, "pending" => -> { Subscriber.where(confirmed_at: nil, unsubscribed_at: nil) },
        "unsubscribed" => -> { Subscriber.where.not(unsubscribed_at: nil) }
      }.freeze

      def index
        scope = STATUSES.fetch(params[:status].to_s, -> { Subscriber.all }).call
        scope = scope.where("email LIKE ?", "%#{Subscriber.sanitize_sql_like(params[:q].to_s.strip.downcase)}%") if params[:q].present?
        rows, page = paginate(scope.order(created_at: :desc))
        render json: { items: rows.map { |s| row(s) }, **page, counts: STATUSES.transform_values { |f| f.call.count }, monthly: monthly_status }
      end

      def destroy
        Subscriber.find(params[:id]).destroy!
        head :no_content
      end

      # Sends this month's issue to everyone who hasn't had it, in the background.
      def send_monthly
        return render(json: { error: "邮件还没配置好：请先在系统设置里填写 Resend" }, status: :unprocessable_content) if Rails.env.production? && !Setting.mail_ready?
        return render(json: { error: "正在发送中" }, status: :conflict) if Rails.cache.read("monthly-send-running")
        MonthlySendJob.perform_later
        render json: monthly_status.merge(started: true)
      end

      # Sends this month's issue to one subscribed address, to check it before sending to all.
      def send_test
        send = MonthlySend.new
        sent, = send.deliver(only: params[:email])
        return render(json: { error: "这个邮箱不是已确认的订阅用户" }, status: :unprocessable_content) if sent.zero?
        render json: { sent: true }
      end

      private

      def monthly_status
        send = MonthlySend.new
        { month: send.month, pending: send.pending.count, sent: send.sent_count,
          running: Rails.cache.read("monthly-send-running").present?, last: Rails.cache.read("monthly-send-last") }
      rescue MonthlySend::Error => e
        { error: e.message }
      end

      def row(s)
        status = s.unsubscribed_at ? "unsubscribed" : s.confirmed_at ? "active" : "pending"
        { id: s.id, email: s.email, locale: s.locale, status: status, created_at: s.created_at, confirmed_at: s.confirmed_at,
          unsubscribed_at: s.unsubscribed_at, last_sent_month: s.last_sent_month&.strftime("%Y-%m") }
      end
    end
  end
end
