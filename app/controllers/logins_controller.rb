# Visitor sign-in: Google, or a one-time link sent by email (for places Google can't be
# reached). Links from emails open a page with a button, because mail scanners open links.
class LoginsController < ApplicationController
  GOOGLE_STATE = :rs_google # short-lived encrypted cookie: state, nonce, locale, return_to

  before_action :side_panel, only: %i[new email]

  def new
    return redirect_to(safe_return_to(params[:return_to]) || account_path, status: :see_other) if signed_in?
    @return_to = safe_return_to(params[:return_to])
    @google = GoogleAuth.ready?
  end

  def email
    @return_to = safe_return_to(params[:return_to])
    @google = GoogleAuth.ready?
    return redirect_to(login_sent_path, status: :see_other) if params[:website].present? # bots fill in every field
    key = ["login-mail", request.remote_ip, Time.current.strftime("%Y%m%d%H")]
    if (Rails.cache.increment(key, 1, expires_in: 1.hour) || 1) > User::PER_HOUR
      @error = :busy
      return render(:new, status: :too_many_requests)
    end
    unless User.request_login(params[:email], I18n.locale.to_s)
      @error = :email
      @email = params[:email].to_s.first(254)
      return render(:new, status: :unprocessable_content)
    end
    cookies.encrypted[:rs_return] = { value: @return_to, expires: 1.hour, httponly: true, same_site: :lax } if @return_to
    redirect_to login_sent_path, status: :see_other
  end

  def sent
  end

  def link_page
    @user = User.find_by_token_for(:login, params[:token])
  end

  def link
    user = User.find_by_token_for(:login, params[:token])
    return redirect_to(login_link_path(token: params[:token]), status: :see_other) unless user
    sign_in!(user)
    to = safe_return_to(cookies.encrypted[:rs_return])
    cookies.delete(:rs_return)
    redirect_to to || account_path(welcome: 1), status: :see_other
  end

  def google
    return redirect_to(login_path, status: :see_other) unless GoogleAuth.ready?
    state = SecureRandom.urlsafe_base64(24)
    nonce = SecureRandom.urlsafe_base64(24)
    cookies.encrypted[GOOGLE_STATE] = { value: { "state" => state, "nonce" => nonce, "locale" => I18n.locale.to_s,
                                                 "return_to" => safe_return_to(params[:return_to]) }.to_json,
                                        expires: 10.minutes, httponly: true, same_site: :lax, secure: Rails.env.production? }
    redirect_to GoogleAuth.authorize_url(redirect_uri: google_callback_url, state: state, nonce: nonce, locale: I18n.locale.to_s),
                allow_other_host: true, status: :see_other
  end

  # Google sends people back here (one fixed address, registered with Google).
  def google_callback
    saved = JSON.parse(cookies.encrypted[GOOGLE_STATE].to_s) rescue {}
    cookies.delete(GOOGLE_STATE)
    locale = saved["locale"].presence_in(Setting::LOCALES) || I18n.default_locale.to_s
    I18n.with_locale(locale) do
      back = login_path(locale: (locale unless locale == I18n.default_locale.to_s), failed: 1)
      return redirect_to(back, status: :see_other) if params[:error].present? || saved["state"].blank? ||
        !ActiveSupport::SecurityUtils.secure_compare(saved["state"], params[:state].to_s)
      claims = GoogleAuth.claims(code: params[:code], redirect_uri: google_callback_url, nonce: saved["nonce"])
      sign_in!(User.from_google(claims, locale))
      redirect_to safe_return_to(saved["return_to"]) || account_path(locale: (locale unless locale == I18n.default_locale.to_s), welcome: 1),
                  status: :see_other
    rescue GoogleAuth::Error, ActiveRecord::RecordInvalid => e
      Rails.logger.warn("[google login] #{e.class}: #{e.message}")
      redirect_to back, status: :see_other
    end
  end

  def destroy
    sign_out!
    redirect_to root_path, status: :see_other
  end

  private

  # Left panel of the login page: this month's three fastest risers and two site-wide numbers.
  def side_panel
    @risers = Site.trending.limit(3).to_a
    @panel_stats = { sites: Site.ranked_count, rising: Site.trending.where("growth_3m >= 1").count }
  end
end
