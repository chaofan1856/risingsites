class HomeController < ApplicationController
  cache_page :index
  def index
    @month = DataMonth.current
    @boards = {
      trending: Site.trending.includes(:monthly_ranks).limit(10).to_a,
      newly_listed: Site.newly_listed.includes(:monthly_ranks).limit(10).to_a,
      top: Site.top.includes(:monthly_ranks).limit(10).to_a,
      monetized: Site.monetized.includes(:monthly_ranks).limit(10).to_a
    }
    @spotlight = @boards[:trending].first
    @hot = (Site.top.limit(3).pluck(:domain) + @boards[:trending].first(3).map(&:domain)).uniq
    @site_count = Site.ranked_count
    @stats = {
      sites: @site_count,
      rising: Site.cached_count(:rising) { Site.trending.where("growth_3m >= 1") },
      fresh: Site.cached_count(:newly_listed) { Site.newly_listed },
      paying: Site.cached_count(:monetized) { Site.monetized }
    }
    @categories = category_cards
    @fresh = Site.newly_listed.reorder(first_seen_on: :desc, latest_rank: :asc).includes(:monthly_ranks).limit(8).to_a
    @articles = Article.published.where(locale: I18n.locale.to_s).newest.limit(3).to_a
    @suggestions = Site.visible.order(:latest_rank).limit(300).pluck(:domain)
  end

  private

  def category_cards
    counts = Rails.cache.fetch(["category-counts", DataMonth.current], expires_in: DataMonth::STATS_TTL) { Site.visible.group(:category).count }
    leader_ids = Rails.cache.fetch(["category-leaders", DataMonth.current], expires_in: DataMonth::STATS_TTL) do
      Site.trending.unscope(:order).select("DISTINCT ON (category) sites.id, sites.category").order(:category, growth_3m: :desc).to_h { |s| [s.category, s.id] }
    end
    leaders = Site.where(id: leader_ids.values).index_by(&:category)
    Site::CATEGORIES.map { |c| { key: c, count: counts[c].to_i, leader: leaders[c] } }
  end
end
