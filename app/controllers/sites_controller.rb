class SitesController < ApplicationController
  HISTORY_FREE = 12
  rate_limit to: 60, within: 1.minute, only: :search, with: -> { too_many_requests }
  PER_PAGE = 20
  SIMILAR_PAGE = 24

  def show
    domain = SiteSearch.normalize(params[:id])
    return redirect_to(site_path(id: domain), status: :moved_permanently) if domain.present? && domain != params[:id]
    # Any real domain can be opened: unknown ones are looked up on the spot.
    @site = SiteLookup.find_or_create(domain, ip: request.remote_ip)
    @site = SiteLookup.refresh(@site) if @site && @site.crawled_at.nil?
    SiteLookup.refresh_later(@site) if @site
    if @site.nil? || @site.adult?
      prepare_not_found(params[:id])
      return render("sites/not_found", status: :not_found)
    end
    return show_unranked if @site.latest_rank.nil?
    @all_ranks = @site.monthly_ranks.to_a
    # Without an account: the last 12 months (older months aren't even in the page).
    @history_locked = !signed_in? && @all_ranks.size > HISTORY_FREE
    @ranks = @history_locked ? @all_ranks.last(HISTORY_FREE) : @all_ranks
    # A million of these, so no copy is kept on our disk (PageCache), but a CDN may keep one.
    response.headers["Cache-Control"] = signed_in? ? PageCache::PRIVATE : PageCache::CACHE_CONTROL unless params[:checked]
    response.headers["Vary"] = "Cookie"
    # The similar-sites search scans the whole table; its answer only changes with the data month.
    similar_ids = Rails.cache.fetch(["similar-ids", @site.id, DataMonth.current], expires_in: 1.week) { @site.similar(6).map(&:id) }
    @similar = Site.visible.where(id: similar_ids).includes(:monthly_ranks).index_by(&:id).values_at(*similar_ids).compact
    @neighbors = @site.neighbors
    @positions = @site.board_positions
    @month = DataMonth.current
  end

  # Sites like this one (SimilarSites): a page of its own, for "alternatives to X" searches.
  def similar
    domain = SiteSearch.normalize(params[:id])
    return redirect_to(similar_site_path(id: domain), status: :moved_permanently) if domain.present? && domain != params[:id]
    @site = Site.visible.find_by(domain: domain)
    return redirect_to(site_path(id: domain), status: :see_other) unless @site
    response.headers["Cache-Control"] = signed_in? ? PageCache::PRIVATE : PageCache::CACHE_CONTROL
    response.headers["Vary"] = "Cookie"
    @similar = @site.similar(SIMILAR_PAGE).includes(:monthly_ranks).to_a
    @month = DataMonth.current
  end

  # "Check again" on a site outside the top million: reads the homepage now, once an hour at most.
  # Every month of one site's rank and estimated visits, as CSV.
  def history
    site = Site.find_by(domain: SiteSearch.normalize(params[:id]))
    return head(:not_found) if site.nil? || site.adult? || site.latest_rank.nil?
    return unless require_login!
    send_csv(SitesCsv.history(site), "risingsites-#{site.domain}-history")
  end

  def recheck
    site = Site.find_by(domain: SiteSearch.normalize(params[:id]))
    return head(:not_found) if site.nil? || site.adult?
    if site.crawled_at && site.crawled_at > SiteLookup::RECHECK_AFTER.ago
      result = "wait"
    else
      SiteLookup.refresh(site)
      result = "done"
    end
    # No cookies on this site, so the outcome travels in the address rather than the flash.
    redirect_to site_path(id: site.domain, checked: result), status: :see_other
  end

  def search
    @search = SiteSearch.new(params[:q], category: params[:category], sort: params[:sort])
    @q = @search.q
    # A web address goes straight to its report, ranked or not.
    if params[:category].blank? && params[:sort].blank? && (@search.exact || @search.looks_like_domain?)
      return redirect_to(site_path(id: @search.exact&.domain || @q))
    end
    @counts = @search.category_counts
    @total = @counts.values.sum
    scope = @search.scope
    @filtered_total = @search.category ? @counts[@search.category].to_i : @total
    @pages = [(@filtered_total / PER_PAGE.to_f).ceil, 1].max
    @page = params[:page].to_i.clamp(1, @pages)
    @sites = scope.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).includes(:monthly_ranks).to_a
    @suggestions = @total.zero? ? @search.suggestions : []
    @topics = @search.topics
    prepare_empty if @q.blank? || @total.zero?
  end

  private

  # A domain outside the top million: what its homepage and registry say, no traffic figures.
  def show_unranked
    @month = DataMonth.current
    @similar = @site.category.in?([nil, "other"]) ? [] : Site.visible.where(category: @site.category).order(:latest_rank).limit(6).to_a
    render "sites/unranked"
  end

  def prepare_not_found(raw)
    @search = SiteSearch.new(raw)
    @q = @search.q
    @suggestions = @search.suggestions
    @partial = @search.base.order(:latest_rank).limit(5).to_a
    prepare_empty
  end

  def prepare_empty
    @popular = Site.top.limit(4).pluck(:domain) + Site.trending.limit(4).pluck(:domain)
    @month = DataMonth.current
  end
end
