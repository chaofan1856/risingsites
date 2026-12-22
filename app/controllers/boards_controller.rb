class BoardsController < ApplicationController
  cache_page :index, :trending, :yearly, :newly_listed, :top, :monetized, params: %w[category tld sort provider page]
  PER_PAGE = BoardPage::PER_PAGE
  PODIUM = 3
  SORTS = BoardPage::SORTS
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

  def trending = board(:trending)
  def yearly = board(:yearly)
  def newly_listed = board(:newly_listed)
  def top = board(:top)
  def monetized = board(:monetized)

  private

  def board(key)
    @board = key
    @month = DataMonth.current
    @category = params[:category].presence_in(Site::CATEGORIES)
    @sort = params[:sort].presence_in(SORTS[key]) || SORTS[key].first
    @provider = params[:provider].presence_in(PROVIDERS) if key == :monetized
    @tlds = BoardPage.tlds(key)
    @tld = params[:tld].presence_in(@tlds)
    filters = { sort: @sort, category: @category, tld: @tld, provider: @provider }
    if request.format.csv?
      return send_csv(BoardPage.scope(key, **filters), ["risingsites", key.to_s.dasherize, @category, @tld, @provider, @month.strftime("%Y-%m")].compact.join("-"))
    end

    requested = [params[:page].to_i, 1].max
    @total, ids = BoardPage.fetch(key, **filters, page: requested)
    @pages = [(@total / PER_PAGE.to_f).ceil, 1].max
    @page = requested.clamp(1, @pages)
    offset = (@page - 1) * PER_PAGE
    # Without an account only the first page; the rest isn't even in the page.
    @locked = @page > 1 && !signed_in?
    # visible: a site hidden since the list was worked out drops out at once.
    rows = @locked ? [] : Site.visible.where(id: ids).includes(:monthly_ranks).index_by(&:id).values_at(*ids).compact

    @podium = @page == 1 ? rows.shift(PODIUM) : []
    @sites = rows
    @offset = offset + @podium.size
    @filtered = !filters_empty?
    render :show
  end

  def filters_empty?
    @category.nil? && @tld.nil? && @provider.nil? && @sort == SORTS[@board].first
  end
end
