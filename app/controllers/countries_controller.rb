class CountriesController < ApplicationController
  cache_page :index, :show, params: %w[category sort page]
  SORTS = %w[visits growth newest].freeze
  PER_PAGE = 100

  def index
    @month = DataMonth.current
    @countries = CountryStats.overview
  end

  def show
    @country = CountryStats.find(params[:code])
    return redirect_to(countries_path) unless @country
    @code = @country[:code]
    return redirect_to(country_path(code: @code.downcase)) unless params[:code] == @code.downcase
    @month = DataMonth.current
    @category = params[:category].presence_in(Site::CATEGORIES)
    @sort = params[:sort].presence_in(SORTS) || "visits"
    @cats = CountryStats.categories(@code)
    scope = CountryStats.scope(@code)
    scope = scope.where(category: @category) if @category
    scope = case @sort
            when "growth" then scope.where("latest_rank > ?", 1_000).where.not(growth_3m: nil).order(growth_3m: :desc)
            when "newest" then scope.order(Arel.sql("first_seen_on DESC NULLS LAST"), :latest_rank)
            else scope.order(:latest_rank)
            end
    respond_to do |format|
      format.html do
        @total = scope.count
        @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
        @page = params[:page].to_i.clamp(1, @pages)
        @offset = (@page - 1) * PER_PAGE
        @sites = scope.includes(:monthly_ranks).offset(@offset).limit(PER_PAGE).to_a
        @others = CountryStats.overview.reject { |c| c[:code] == @code }.first(12)
      end
      format.csv { send_csv(scope, "risingsites-#{@code.downcase}-#{@month.strftime('%Y-%m')}") }
    end
  end
end
