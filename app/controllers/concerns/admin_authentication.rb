# Admin sign-in: one owner account from ADMIN_EMAIL / ADMIN_PASSWORD (admin / admin outside
# production). In production the console stays closed until both are set.
module AdminAuthentication
  extend ActiveSupport::Concern
  SESSION_TTL = 12.hours

  private

  def admin_credentials
    email = ENV["ADMIN_EMAIL"].presence || (Rails.env.production? ? nil : "admin")
    password = ENV["ADMIN_PASSWORD"].presence || (Rails.env.production? ? nil : "admin")
    [ email, password ] if email && password
  end

  def admin_login_configured? = admin_credentials.present?

  def valid_admin_login?(email, password)
    expected = admin_credentials or return false
    (ActiveSupport::SecurityUtils.secure_compare(email.to_s.strip.downcase, expected[0].downcase) &
      ActiveSupport::SecurityUtils.secure_compare(password.to_s, expected[1]))
  end

  # The session also remembers which password it was opened with, so changing
  # ADMIN_PASSWORD signs every device out.
  def password_stamp = Digest::SHA256.hexdigest("#{admin_credentials&.join("\0")}#{Rails.application.secret_key_base}")[0, 16]

  def admin_signed_in?
    admin_login_configured? && session[:admin_until].to_i > Time.current.to_i && session[:admin_stamp] == password_stamp
  end

  def sign_in_admin!
    reset_session
    session[:admin_until] = SESSION_TTL.from_now.to_i
    session[:admin_stamp] = password_stamp
    session[:admin_email] = admin_credentials[0]
  end
end
