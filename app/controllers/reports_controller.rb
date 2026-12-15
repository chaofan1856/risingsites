class ReportsController < ApplicationController
  cache_page :index, :show
  def index
    @summaries = MonthlyReport.summaries
  end

  def show
    @report = MonthlyReport.find(params[:month])
    return not_found unless @report
    return send_csv(SitesCsv.report(@report), "risingsites-monthly-#{@report.to_param}") if request.format.csv?
    @risers = @report.risers
    @trail = @report.trail(@risers + @report.newcomers + @report.top)
  end

  private

  def not_found
    @path = request.path
    @guesses = [[t("monthly.title"), reports_path]]
    @site_guesses = []
    @popular = Site.top.limit(6).pluck(:domain)
    render "errors/not_found", status: :not_found
  end
end
