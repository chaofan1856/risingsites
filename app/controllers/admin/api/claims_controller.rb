module Admin
  module Api
    # Verified owner claims and the feedback owners send.
    class ClaimsController < BaseController
      def index
        scope = SiteClaim.includes(:site).where.not(verified_at: nil)
        scope = scope.where.not(feedback: [ nil, "" ]).where(feedback_done_at: nil) if params[:filter] == "open"
        scope = scope.where.not(feedback: [ nil, "" ]) if params[:filter] == "feedback"
        rows, page = paginate(scope.order(Arel.sql("feedback_at DESC NULLS LAST, verified_at DESC")))
        render json: { items: rows.map { |c| row(c) }, **page }
      end

      # done: true / false (feedback handled).
      def update
        claim = SiteClaim.find(params[:id])
        claim.update!(feedback_done_at: ActiveModel::Type::Boolean.new.cast(params[:done]) ? Time.current : nil)
        render json: row(claim)
      end

      # Withdraw a claim (wrong owner, domain changed hands). The site keeps its data but is no
      # longer marked as owner-edited once no verified claim is left.
      def destroy
        claim = SiteClaim.find(params[:id])
        site = claim.site
        claim.destroy!
        site.update_columns(claimed_at: nil) unless site.site_claims.where.not(verified_at: nil).exists?
        StatsCache.changed!
        head :no_content
      end

      private

      def row(c)
        { id: c.id, site_id: c.site_id, domain: c.site.domain, name: c.site.name, verified_by: c.verified_by, verified_at: c.verified_at,
          feedback: c.feedback, feedback_at: c.feedback_at, feedback_done_at: c.feedback_done_at }
      end
    end
  end
end
