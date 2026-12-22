module Admin
  module Api
    # Visitors who made an account (Google or an email link).
    class UsersController < BaseController
      def index
        scope = User.all
        scope = scope.where("email LIKE ?", "%#{User.sanitize_sql_like(params[:q].to_s.strip.downcase)}%") if params[:q].present?
        scope = scope.where.not(google_uid: nil) if params[:via] == "google"
        scope = scope.where(google_uid: nil) if params[:via] == "email"
        rows, page = paginate(scope.includes(:membership).order(created_at: :desc))
        render json: { items: rows.map { |u| row(u) }, **page,
                       counts: { all: User.count, google: User.where.not(google_uid: nil).count, week: User.where(created_at: 7.days.ago..).count,
                                 active: User.where(last_sign_in_at: 30.days.ago..).count },
                       google_ready: GoogleAuth.ready? }
      end

      # Deletes the account (the person is signed out everywhere, as the cookie no longer matches).
      def destroy
        User.find(params[:id]).close!
        head :no_content
      rescue StripeClient::Error => e
        render json: { error: "没有删除：取消订阅失败（#{e.message}）" }, status: :unprocessable_content
      end

      private

      def row(u)
        { id: u.id, email: u.email, name: u.name, avatar_url: u.avatar_url, via: u.google_uid ? "google" : "email", locale: u.locale,
          sign_in_count: u.sign_in_count, last_sign_in_at: u.last_sign_in_at, created_at: u.created_at,
          member: u.member?, member_until: u.membership&.paid_until, member_cancels: u.membership&.cancels }
      end
    end
  end
end
