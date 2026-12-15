# Articles written in the admin, per language (后台 → 文章).
class ArticlesController < ApplicationController
  PER_PAGE = 12
  cache_page :index, :show, params: %i[page]

  def index
    scope = Article.published.where(locale: I18n.locale.to_s)
    @total = scope.count
    @pages = [ (@total / PER_PAGE.to_f).ceil, 1 ].max
    @page = params[:page].to_i.clamp(1, @pages)
    @articles = scope.newest.offset((@page - 1) * PER_PAGE).limit(PER_PAGE).to_a
  end

  def show
    @article = Article.published.find_by(locale: I18n.locale.to_s, slug: params[:slug].to_s.downcase)
    unless @article
      # The article exists, just not in this language (e.g. after switching languages).
      return redirect_to(articles_path) if Article.published.exists?(slug: params[:slug].to_s.downcase)
      raise ActiveRecord::RecordNotFound
    end
    @alternate_locales = @article.published_locales.map(&:to_sym)
    domains = ArticleMarkdown.domains_in(@article.body)
    @sites = Site.visible.where(domain: domains).includes(:monthly_ranks).index_by(&:domain)
    @more = Article.published.where(locale: @article.locale).where.not(id: @article.id).newest.limit(3).to_a
  end
end
