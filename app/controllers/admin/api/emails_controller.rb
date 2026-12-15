module Admin
  module Api
    # Log of emails the site sent (confirmations, monthly reports, admin tests).
    class EmailsController < BaseController
      def index
        scope = EmailMessage.newest
        scope = scope.where(status: params[:status]) if params[:status].in?(EmailMessage::STATUSES)
        scope = scope.where(kind: params[:kind]) if params[:kind].present?
        scope = scope.where("to_address LIKE ?", "%#{EmailMessage.sanitize_sql_like(params[:q].to_s.strip.downcase)}%") if params[:q].present?
        rows, page = paginate(scope)
        render json: { items: rows.as_json(only: %i[id kind to_address subject status provider_id error created_at]), **page,
                       kinds: EmailMessage.distinct.pluck(:kind).compact }
      end
    end
  end
end
