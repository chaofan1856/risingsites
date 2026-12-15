class CategoriesController < ApplicationController
  cache_page :index, :show, params: %w[sort page]
  SORTS = %w[visits growth newest].freeze
  PER_PAGE = 100

  def index
    @month = DataMonth.current
    @cats = CategoryStats.overview
    @order = params[:sort] == "growth" ? "growth" : (params[:sort] == "count" ? "count" : "visits")
    @cats = case @order
            when "growth" then @cats.sort_by { |c| -(c[:median] || -Float::INFINITY) }
            when "count" then @cats.sort_by { |c| -c[:count] }
            else @cats.sort_by { |c| -c[:visits] }
            end
  end

  def show
    @key = params[:id].presence_in(Site::CATEGORIES)
    return redirect_to(categories_path) unless @key
    @month = DataMonth.current
    @stats = CategoryStats.new(@key)
    @lists = @stats.lists
    @sort = params[:sort].presence_in(SORTS) || "visits"
    all = @stats.scope
    all = case @sort
          when "growth" then all.order(Arel.sql("growth_3m DESC NULLS LAST"))
          when "newest" then all.order(first_seen_on: :desc, latest_rank: :asc)
          else all.order(:latest_rank)
          end
    @total = @stats.count
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @offset = (@page - 1) * PER_PAGE
    @sites = all.includes(:monthly_ranks).offset(@offset).limit(PER_PAGE).to_a
    @others = CategoryStats.overview.reject { |c| c[:key] == @key }
  end
end
