module Admin
  module Api
    # Share pictures for monthly report pages, drawn in the console.
    class ReportCoversController < BaseController
      def show
        render json: { month: report.to_param, locales: ReportCover.data_for(report),
                       done: I18n.available_locales.select { |l| ReportCover.path(report.month, l).file? } }
      end

      def create
        locale = params[:locale].to_s.presence_in(I18n.available_locales.map(&:to_s)) or return render(json: { error: "语言不对" }, status: :unprocessable_content)
        ReportCover.save!(report.month, locale, params[:image])
        StatsCache.drop_pages
        render json: { url: ReportCover.url(report.month, locale) }
      rescue ArgumentError => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      private

      def report
        month = params[:month] == "latest" ? DataMonth.current.strftime("%Y-%m") : params[:month]
        @report ||= MonthlyReport.find(month) || raise(ActiveRecord::RecordNotFound)
      end
    end
  end
end
