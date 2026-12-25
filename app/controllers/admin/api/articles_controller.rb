module Admin
  module Api
    # 文章: articles per language; translations share a slug.
    class ArticlesController < BaseController
      def index
        scope = Article.order(Arel.sql("published_at IS NOT NULL, published_at DESC"), updated_at: :desc)
        scope = scope.where(locale: params[:locale]) if params[:locale].present?
        locales_by_slug = Article.pluck(:slug, :locale).group_by(&:first).transform_values { |r| r.map(&:last) }
        render json: scope.map { |a| row(a).merge(translations: locales_by_slug[a.slug] - [ a.locale ]) }
      end

      def show = render(json: row(Article.find(params[:id]), body: true))

      def create
        article = Article.new(article_params)
        return render_errors(article) unless article.save
        StatsCache.drop_pages
        render json: row(article), status: :created
      end

      def update
        article = Article.find(params[:id])
        return render_errors(article) unless article.update(article_params)
        StatsCache.drop_pages
        render json: row(article)
      end

      def destroy
        article = Article.find(params[:id])
        ArticleCover.remove(article.cover_url) unless Article.where(cover_url: article.cover_url).where.not(id: article.id).exists?
        article.destroy!
        StatsCache.drop_pages
        head :no_content
      end

      # The body as it will look, for the editor's preview tab ({{site}} cards as plain links).
      def preview
        md = ArticleMarkdown.new(params[:body].to_s.first(100_000))
        missing = ArticleMarkdown.domains_in(params[:body]) - Site.visible.where(domain: ArticleMarkdown.domains_in(params[:body])).pluck(:domain)
        render json: { html: md.to_html, missing_sites: missing }
      end

      # What the console still has to draw (covers.js): articles, and the newest monthly report.
      def covers_due
        month = DataMonth.current
        report = MonthlyReport.find(month.strftime("%Y-%m")) if I18n.available_locales.any? { |l| !ReportCover.path(month, l).file? }
        render json: { articles: ArticleCover.due.first(30).map(&:id), report: report&.to_param }
      end

      def cover_data = render(json: ArticleCover.data_for(Article.find(params[:id])))

      # The cover drawn in the console, as a JPEG data URL.
      def cover
        article = Article.find(params[:id])
        article.update!(cover_url: ArticleCover.save!(article, params[:image]))
        StatsCache.drop_pages
        render json: row(article)
      rescue ArgumentError => e
        render json: { error: e.message }, status: :unprocessable_content
      end

      # Drafts of this month's data story in every language (MonthlyArticleDraft).
      def monthly_draft
        draft = MonthlyArticleDraft.new
        made = draft.create!
        return render(json: { error: "只有一个月的数据，还没有可比较的变化" }, status: :unprocessable_content) if made.empty? && !Article.exists?(slug: draft.slug)
        render json: { slug: draft.slug, created: made }
      end

      private

      def article_params = params.require(:article).permit(:locale, :slug, :title, :summary, :body, :cover_url, :published_at)

      def row(a, body: false)
        a.as_json(only: %i[id locale slug title summary cover_url published_at updated_at]).merge(status: a.status).tap do |h|
          h[:body] = a.body if body
        end
      end
    end
  end
end
