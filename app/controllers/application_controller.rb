class ApplicationController < ActionController::Base
  include BotGuard
  include PageCache
  include UserLogin
  # No Rails session: a signed-in visitor is known by the rs_user cookie alone (UserLogin).
  before_action { request.session_options[:skip] = true }
  # Rails' CSRF tokens live in the session, which never reaches the browser here, so every
  # form post would fail. Instead, a POST must come from one of our own pages: browsers say
  # where a request started (Sec-Fetch-Site, Origin) and other sites can't fake that. Owner
  # actions also need the secret key in the address, which other sites don't know.
  skip_forgery_protection
  before_action :same_origin_only, unless: -> { request.get? || request.head? }
  allow_browser versions: :modern
  around_action :switch_locale

  private

  CSV_PER_HOUR = 30

  # Sends a CSV download (see SitesCsv). The data is the same as on the page, but a script
  # could pull every board in every combination, so downloads are capped per visitor.
  def send_csv(data_or_scope, name)
    return unless require_login!
    key = "csv:#{request.remote_ip}:#{Time.current.strftime("%Y%m%d%H")}"
    return too_many_requests if (Rails.cache.increment(key, 1, expires_in: 1.hour) || 1) > CSV_PER_HOUR
    data = data_or_scope.is_a?(String) ? data_or_scope : SitesCsv.sites(data_or_scope)
    expires_in 1.hour, private: true
    send_data data, type: "text/csv; charset=utf-8", filename: "#{name}.csv", disposition: "attachment"
  end

  # For rate_limit: a friendly page in the visitor's language (also sent to scripts as 429).
  def too_many_requests
    response.headers["Retry-After"] = "300"
    render "errors/too_many", status: :too_many_requests
  end

  def same_origin_only
    fetch_site = request.headers["Sec-Fetch-Site"]
    origin = request.headers["Origin"]
    ok = if fetch_site.present? then fetch_site.in?(%w[same-origin none])
         elsif origin.present? then origin == request.base_url
         else false
         end
    head :forbidden unless ok
  end

  def switch_locale(&action)
    locale = params[:locale].presence_in(I18n.available_locales.map(&:to_s)) || I18n.default_locale
    I18n.with_locale(locale, &action)
  end

  def default_url_options
    I18n.locale == I18n.default_locale ? {} : { locale: I18n.locale }
  end
end
