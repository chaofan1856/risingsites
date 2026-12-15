module Admin
  module Api
    class SessionsController < BaseController
      skip_before_action :require_admin
      # Signing in needs the password anyway; a tab whose token went stale can still sign in.
      skip_forgery_protection only: :create
      rate_limit to: 10, within: 5.minutes, only: :create, with: -> { render json: { error: "尝试次数太多，请 5 分钟后再试" }, status: :too_many_requests }

      def show
        render json: { signed_in: admin_signed_in?, configured: admin_login_configured?, email: (session[:admin_email] if admin_signed_in?) }
      end

      def create
        return render(json: { error: "服务器还没有设置 ADMIN_EMAIL 和 ADMIN_PASSWORD" }, status: :forbidden) unless admin_login_configured?
        if valid_admin_login?(params[:email], params[:password])
          Rails.logger.info("[admin] sign-in from #{request.remote_ip}")
          sign_in_admin!
          render json: { signed_in: true, csrf: form_authenticity_token }
        else
          Rails.logger.warn("[admin] failed sign-in from #{request.remote_ip}")
          render json: { error: "邮箱或密码不对" }, status: :unauthorized
        end
      end

      def destroy
        reset_session
        render json: { signed_in: false, csrf: form_authenticity_token }
      end
    end
  end
end
