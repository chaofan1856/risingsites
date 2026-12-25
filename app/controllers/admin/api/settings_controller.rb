module Admin
  module Api
    class SettingsController < BaseController
      before_action :set_group, only: %i[show update]

      def show = render(json: Setting.group_values(@group))

      def update
        fields = Setting::FIELDS.select { |_, f| f[:group] == @group }
        values = params.fetch(:settings, {}).permit(*fields.map { |k, f| f[:type] == :locales ? { k => Setting::LOCALES } : k }).to_h
        if (error = SettingsCheck.error(values))
          return render(json: { error: error }, status: :unprocessable_content)
        end
        clear = Array(params[:clear]) & fields.keys
        # A new Stripe key may belong to another account: connect again (Billing.connect!).
        clear |= %w[billing.stripe_webhook_secret billing.portal_id] if values["billing.stripe_secret_key"].present? || clear.include?("billing.stripe_secret_key")
        Setting.update_all_from(values.except("billing.stripe_webhook_secret", "billing.portal_id"), clear: clear)
        StatsCache.drop_pages if @group.in?(%w[site seo analytics ads billing mail]) # these show on cached pages
        render json: Setting.group_values(@group)
      end

      def mail_test
        to = params[:to].to_s.strip
        return render(json: { error: "请输入收件邮箱" }, status: :unprocessable_content) unless to.match?(URI::MailTo::EMAIL_REGEXP)
        AdminMailer.test_email(to).deliver_now
        render json: { sent: true, via: Setting.mail_ready? ? "resend" : "file" }
      rescue ResendClient::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      def mail_domains
        render json: ResendClient.new.domains.map { |d| d.slice("name", "status", "region", "created_at") }
      rescue ResendClient::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      private

      def set_group
        @group = params[:group].presence_in(Setting::GROUPS) or raise ActiveRecord::RecordNotFound
      end
    end
  end
end
