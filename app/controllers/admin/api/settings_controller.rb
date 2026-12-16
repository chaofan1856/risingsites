module Admin
  module Api
    class SettingsController < BaseController
      before_action :set_group, only: %i[show update]

      def show
        data = Setting.group_values(@group)
        data = data.merge(clicks: AffiliateClick.totals, names: Registrars::LIST.transform_values(&:first)) if @group == "affiliate"
        render json: data
      end

      def update
        fields = Setting::FIELDS.select { |_, f| f[:group] == @group }
        values = params.fetch(:settings, {}).permit(*fields.map { |k, f| f[:type] == :locales ? { k => Setting::LOCALES } : k }).to_h
        if (error = invalid(values))
          return render(json: { error: error }, status: :unprocessable_content)
        end
        Setting.update_all_from(values, clear: Array(params[:clear]) & fields.keys)
        clear_public_cache if @group.in?(%w[site seo analytics]) # these show on every page
        show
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

      def invalid(v)
        if (creds = v["analytics.ga_credentials"]).present?
          parsed = JSON.parse(creds) rescue nil
          return "服务账号密钥需要是 Google Cloud 下载的 JSON（包含 client_email 和 private_key）" unless parsed.is_a?(Hash) && parsed["client_email"].present? && parsed["private_key"].present?
        end
        return "GA4 衡量 ID 格式应为 G-XXXXXXX" if v["analytics.ga_measurement_id"].present? && v["analytics.ga_measurement_id"] !~ /\AG-[A-Z0-9]+\z/
        return "GTM 容器 ID 格式应为 GTM-XXXXXXX" if v["analytics.gtm_id"].present? && v["analytics.gtm_id"] !~ /\AGTM-[A-Z0-9]+\z/
        return "媒体资源 ID 只填数字" if v["analytics.ga_property_id"].present? && v["analytics.ga_property_id"] !~ /\A\d+\z/
        return "分享图需要是 https:// 开头的完整网址" if v["seo.og_image"].present? && v["seo.og_image"] !~ %r{\Ahttps://\S+\z}
        %w[x telegram].each do |k|
          h = v["site.#{k}"].to_s.strip.delete_prefix("@")
          return "账号名只能包含字母、数字和下划线" if h.present? && !h.match?(Setting::HANDLE)
        end
        return "发帖语言只能是网站的六种语言之一" if v.key?("social.locale") && !v["social.locale"].in?(Setting::LOCALES)
        return "频道填 @频道名，或以 -100 开头的数字 ID" if v["social.telegram_chat"].present? && v["social.telegram_chat"] !~ /\A(@[A-Za-z0-9_]{4,32}|-?\d{5,20})\z/
        return "机器人 Token 格式应为 数字:字母串（从 @BotFather 获得）" if v["social.telegram_bot_token"].present? && v["social.telegram_bot_token"] !~ /\A\d+:[\w-]{20,}\z/
        Registrars::LIST.each do |key, (name, _)|
          tpl = v["affiliate.#{key}"].to_s.strip
          return "#{name} 推广链接要以 https:// 开头，并包含 {domain} 或 {url}" if tpl.present? && !Registrars.valid_template?(tpl)
        end
        %w[mail.from].each do |k|
          return "发件人格式：名称 <地址>，例如 RisingSites <report@risingsites.com>" if v.key?(k) && v[k].to_s !~ /\A[^<>]*<[^<>@\s]+@[^<>@\s]+>\z|\A[^<>@\s]+@[^<>@\s]+\z/
        end
        %w[mail.reply_to mail.notify_to].each do |k|
          return "邮箱格式不正确" if v[k].present? && !v[k].match?(URI::MailTo::EMAIL_REGEXP)
        end
        nil
      end
    end
  end
end
