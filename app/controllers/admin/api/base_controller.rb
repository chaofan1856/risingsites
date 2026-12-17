module Admin
  module Api
    # JSON API for the console. Signed in by session cookie (path /admin) + CSRF token.
    class BaseController < ActionController::Base
      include AdminAuthentication

      protect_from_forgery with: :exception
      before_action :require_admin
      after_action { response.headers["Cache-Control"] = "no-store" }

      rescue_from ActiveRecord::RecordNotFound, with: -> { render json: { error: "找不到这条记录" }, status: :not_found }
      rescue_from ActionController::InvalidAuthenticityToken, with: -> { render json: { error: "登录已过期，请刷新页面" }, status: :unprocessable_content }
      rescue_from ActionController::ParameterMissing, with: ->(e) { render json: { error: e.message }, status: :bad_request }

      private

      def require_admin
        render json: { error: "请先登录" }, status: :unauthorized unless admin_signed_in?
      end

      def render_errors(record)
        render json: { error: record.errors.map(&:message).uniq.join("；"), errors: record.errors.to_hash }, status: :unprocessable_content
      end

      def page_params(default = 50)
        per = params[:per].blank? ? default : params[:per].to_i.clamp(1, 200)
        [ [ params[:page].to_i, 1 ].max, per ]
      end

      def paginate(scope, default = 50)
        page, per = page_params(default)
        [ scope.offset((page - 1) * per).limit(per), { page: page, per: per, total: scope.count } ]
      end

      # Public pages are cached by data month; after a hand edit drop the cache so it shows at once.
      def clear_public_cache
        Rails.cache.clear
        RankIndex.reset!
        WarmCacheJob.perform_later
      end
    end
  end
end
