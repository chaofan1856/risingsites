module Admin
  module Api
    class AdsController < BaseController
      def index
        render json: Ad.order(:slot, created_at: :desc).map { |a| row(a) }
      end

      def create
        ad = Ad.new(ad_params)
        ad.save ? render(json: row(ad), status: :created) : render_errors(ad)
      end

      def update
        ad = Ad.find(params[:id])
        ad.update(ad_params) ? render(json: row(ad)) : render_errors(ad)
      end

      def destroy
        Ad.find(params[:id]).destroy!
        head :no_content
      end

      private

      def ad_params
        p = params.require(:ad).permit(:slot, :advertiser, :url, :starts_on, :ends_on, :enabled, :note, title: Setting::LOCALES, body: Setting::LOCALES)
        %i[title body].each { |k| p[k] = Setting.cast(:locales, p[k]) if p.key?(k) }
        p
      end

      def row(a) = a.as_json(only: %i[id slot advertiser title body url starts_on ends_on enabled note updated_at]).merge(status: a.status)
    end
  end
end
