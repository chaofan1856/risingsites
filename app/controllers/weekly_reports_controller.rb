class WeeklyReportsController < ApplicationController
  cache_page :index, :show

  def index
    @reports = WeeklyReport.newest.limit(104).to_a
  end

  def show
    @report = WeeklyReport.for_param(params[:week])
    return if @report
    @path = request.path
    @guesses = [ [ t("weekly.title"), weekly_reports_path ] ]
    @site_guesses = []
    @popular = Site.top.limit(6).pluck(:domain)
    render "errors/not_found", status: :not_found
  end
end
