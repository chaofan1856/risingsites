module Admin
  module Api
    # 自动更新: what the scheduler did, does next, and "run now". The switches are the
    # settings group "updates".
    class UpdatesController < BaseController
      def show
        latest = WeeklyReport.newest.first
        render json: {
          monthly: status("monthly").merge(latest: DataMonth.current.strftime("%Y-%m")),
          weekly: status("weekly").merge(latest: latest&.to_param),
          lists: status("lists").merge(FreeLists.summary),
          mail_ready: Setting.mail_ready?, subscribers: Subscriber.active.count,
          social_ready: SocialPost::CHANNELS.select { |c| MonthlySocial.ready?(c) },
          runs: UpdateRun.newest.limit(20).as_json(only: %i[id kind period status manual message created_at started_at finished_at])
        }
      end

      def create
        AutoUpdate.request!(params[:kind].to_s)
        render json: { requested: true }
      rescue AutoUpdate::Error => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      private

      def status(kind)
        { on: AutoUpdate.on?(kind), next_on: AutoUpdate.next_on(kind), period: AutoUpdate.period(kind),
          open: UpdateRun.open.where(kind: kind).newest.pick(:status) }
      end
    end
  end
end
