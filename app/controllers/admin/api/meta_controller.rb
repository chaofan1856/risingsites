module Admin
  module Api
    # Lists the console needs everywhere: categories, ad slots, languages.
    class MetaController < BaseController
      def show
        render json: {
          categories: Site::CATEGORIES.map { |c| { value: c, label: I18n.t("categories.#{c}", locale: :zh) } },
          slots: AdSlot::FORMATS.map { |k, f| { value: k, label: I18n.t("adv.slots.#{k}.t", locale: :zh), hint: I18n.t("adv.slots.#{k}.d", locale: :zh), format: f } },
          locales: Setting::LOCALES,
          data_month: DataMonth.current.strftime("%Y-%m"),
          email: session[:admin_email]
        }
      end
    end
  end
end
