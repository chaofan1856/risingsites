module Admin
  module Api
    class SeoPagesController < BaseController
      def index = render(json: SeoPage.order(:path))

      def create
        page = SeoPage.new(page_params)
        page.save ? render(json: page, status: :created) : render_errors(page)
      end

      def update
        page = SeoPage.find(params[:id])
        page.update(page_params) ? render(json: page) : render_errors(page)
      end

      def destroy
        SeoPage.find(params[:id]).destroy!
        head :no_content
      end

      private

      def page_params = params.require(:seo_page).permit(:path, :title, :description, :noindex)
    end
  end
end
