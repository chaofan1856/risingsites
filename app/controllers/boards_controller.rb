class BoardsController < ApplicationController
  cache_page :index, :trending, :yearly, :newly_listed, :top, :monetized, params: %w[category tld sort provider page]
  PER_PAGE = 50
  PODIUM = 3
  SORTS = {
    trending: %w[growth visits],
    yearly: %w[growth visits],
    newly_listed: %w[visits newest],
    top: %w[visits],
    monetized: %w[visits growth]
  }.freeze
  PROVIDERS = PaymentScan::PROVIDERS

  BOARD_ICONS = { trending: :trending_up, yearly: :rocket, newly_listed: :sprout, top: :trophy, monetized: :coin }.freeze

  def index
    @month = DataMonth.current
    @boards = {
      trending: [Site.trending, trending_path],
      yearly: [Site.yearly, yearly_path],
      newly_listed: [Site.newly_listed, newly_listed_path],
      top: [Site.top, top_path],
      monetized: [Site.monetized, monetized_path]
    }.to_h do |key, (scope, path)|
      count = Site.cached_count(key) { scope }
      total = key == :top ? [count, 100].min : count
      [key, { sites: scope.includes(:monthly_ranks).limit(5).to_a, total: total, path: path }]
    end
    @countries = CountryStats.overview
  end

  def trending = board(:trending, Site.trending)
  def yearly = board(:yearly, Site.yearly)
  def newly_listed = board(:newly_listed, Site.newly_listed)
  def top = board(:top, Site.top, limit: 100)
  def monetized = board(:monetized, Site.monetized)

  private

  def board(key, scope, limit: nil)
    @board = key
    @month = DataMonth.current
    @category = params[:category].presence_in(Site::CATEGORIES)
    @sort = params[:sort].presence_in(SORTS[key]) || SORTS[key].first
    @provider = params[:provider].presence_in(PROVIDERS) if key == :monetized
    @tlds = Rails.cache.fetch(["board-tlds", key, DataMonth.current], expires_in: DataMonth::STATS_TTL) { tld_options(scope) }
    @tld = params[:tld].presence_in(@tlds)

    scope = scope.in_category(@category)
    scope = scope.where(tld: @tld) if @tld
    scope = scope.where("? = ANY(payment_providers)", @provider) if @provider
    scope = scope.reorder(latest_rank: :asc) if @sort == "visits" && key != :top
    scope = scope.reorder(first_seen_on: :desc, latest_rank: :asc) if @sort == "newest"
    scope = scope.reorder(growth_3m: :desc) if @sort == "growth" && key == :monetized
    scope = scope.reorder(growth_12m: :desc) if @sort == "growth" && key == :yearly
    scope = scope.limit(limit) if limit
    if request.format.csv?
      return send_csv(scope, ["risingsites", key.to_s.dasherize, @category, @tld, @provider, @month.strftime("%Y-%m")].compact.join("-"))
    end

    # Counting, filtering and sorting ~300k sites took 20-30 s on a cold page, and each of the
    # six languages did it again. The answer (total and this page's ids) only changes with the
    # data month, so it is worked out once and shared.
    requested = [params[:page].to_i, 1].max
    @total, ids = Rails.cache.fetch(["board-page", key, @category, @tld, @sort, @provider, requested, DataMonth.current], expires_in: DataMonth::STATS_TTL) do
      total = limit ? [scope.count, limit].min : scope.count
      page = requested.clamp(1, [(total / PER_PAGE.to_f).ceil, 1].max)
      offset = (page - 1) * PER_PAGE
      take = limit ? [PER_PAGE, limit - offset].min : PER_PAGE
      [total, scope.offset(offset).limit(take).pluck(:id)]
    end
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = requested.clamp(1, @pages)
    offset = (@page - 1) * PER_PAGE
    # Without an account only the first page; the rest isn't even in the page.
    @locked = @page > 1 && !signed_in?
    rows = @locked ? [] : Site.where(id: ids).includes(:monthly_ranks).index_by(&:id).values_at(*ids).compact

    @podium = @page == 1 ? rows.shift(PODIUM) : []
    @sites = rows
    @offset = offset + @podium.size
    @filtered = !filters_empty?
    render :show
  end

  def filters_empty?
    @category.nil? && @tld.nil? && @provider.nil? && @sort == SORTS[@board].first
  end

  def tld_options(scope)
    @tld_options ||= scope.unscope(:order, :limit).group(:tld).order(Arel.sql("count(*) desc")).limit(6).pluck(:tld)
  end
end
