module Admin
  module Api
    class AnalyticsController < BaseController
      # Common GA4 Data API failures, with what to fix in Google Cloud / GA.
      HINTS = [
        [ /has not been used|is disabled|SERVICE_DISABLED|API.*not.*enabled/i,
          "在 Google Cloud 控制台为该服务账号所在项目启用「Google Analytics Data API」，几分钟后再刷新。" ],
        [ /sufficient permissions|PERMISSION_DENIED|does not have/i,
          "在 GA4「管理 → 媒体资源访问权限管理」里把服务账号邮箱（client_email）添加为「查看者」。" ],
        [ /invalid_grant|invalid JWT|Invalid JWT Signature|account not found/i,
          "服务账号密钥无效或已删除，请在 Google Cloud 重新生成 JSON 密钥并粘贴到系统设置。" ],
        [ /property|not found|INVALID_ARGUMENT|404/i,
          "媒体资源 ID 应为 GA4「管理 → 媒体资源设置」里的纯数字 ID，不是 G- 开头的衡量 ID。" ]
      ].freeze

      def show
        unless GoogleAnalytics.configured?
          return render(json: { configured: false, tag: Setting.get("analytics.gtm_id").presence || Setting.get("analytics.ga_measurement_id").presence })
        end
        render json: GoogleAnalytics.report(days: params[:days], refresh: params[:refresh].present?).merge("configured" => true)
      rescue GoogleAnalytics::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError, OpenSSL::SSL::SSLError, Errno::ECONNREFUSED, Errno::ECONNRESET => e
        hint = HINTS.find { |re, _| e.message.match?(re) }&.last
        render json: { configured: true, error: [ e.message, hint ].compact.join(" — ") }, status: :unprocessable_content
      end
    end
  end
end
