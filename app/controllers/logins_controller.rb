# Visitor log-in: email and password, or Google. Sign-up is RegistrationsController and
# forgotten passwords PasswordResetsController; all three share the login page look.
class LoginsController < ApplicationController
  include LoginThrottle
  GOOGLE_STATE = :rs_google # short-lived encrypted cookie: state, nonce, locale, return_to

  def new
    return redirect_to(safe_return_to(params[:return_to]) || account_path, status: :see_other) if signed_in?
    @return_to = safe_return_to(params[:return_to])
    @google = GoogleAuth.ready?
  end

  def create
    @return_to = safe_return_to(params[:return_to])
    @google = GoogleAuth.ready?
    @email = params[:email].to_s.strip.first(254)
    return render_error(:busy, :too_many_requests) if throttled?("login", 20) || throttled?("login-#{@email.downcase}", 10)
    user = User.authenticate(@email, params[:password])
    unless user
      known = User.find_by(email: @email.downcase)
      return render_error(known && !known.password? ? :no_password : :wrong, :unprocessable_content)
    end
    sign_in!(user)
    redirect_to @return_to || account_path(welcome: 1), status: :see_other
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

  def render_error(error, status)
    @error = error
    render :new, status: status
  end
end
