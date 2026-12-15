# A visitor who signed in (with Google or a link sent by email) to see full boards, the whole
# history of a site and CSV downloads. Only the email, name and picture are kept.
class User < ApplicationRecord
  EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
  LOGIN_LINK_TTL = 30.minutes
  RESEND_AFTER = 1.minute
  PER_HOUR = 10 # login emails asked for from one address (IP) per hour
  COOKIE = :rs_user

  normalizes :email, with: ->(e) { e.to_s.strip.downcase }
  validates :email, presence: true, uniqueness: true, format: { with: EMAIL }, length: { maximum: 254 }
  validates :locale, inclusion: { in: Setting::LOCALES }

  # A login link works once: signing in changes last_sign_in_at.
  generates_token_for(:login, expires_in: LOGIN_LINK_TTL) { last_sign_in_at&.to_i }
  # The cookie that keeps someone signed in; "sign out everywhere" changes signed_out_at.
  generates_token_for(:cookie, expires_in: 1.year) { signed_out_at&.to_i }

  # Sends a login link unless one went out a moment ago. nil when the address is not valid.
  def self.request_login(email, locale)
    user = find_or_initialize_by(email: email.to_s.strip.downcase)
    user.locale = locale if user.new_record?
    return nil unless user.save
    if user.login_sent_at.nil? || user.login_sent_at < RESEND_AFTER.ago
      UserMailer.login(user, locale).deliver_now
      user.update_column(:login_sent_at, Time.current)
    end
    user
  end

  # The account for a Google sign-in: matched by Google's id, then by (verified) email.
  def self.from_google(claims, locale)
    user = find_by(google_uid: claims["sub"]) || find_or_initialize_by(email: claims["email"].to_s.downcase)
    user.locale = locale if user.new_record?
    user.google_uid = claims["sub"]
    user.name = claims["name"].to_s.first(100).presence || user.name
    user.avatar_url = claims["picture"].to_s.start_with?("https://") ? claims["picture"].to_s.first(500) : user.avatar_url
    user.save!
    user
  end

  def signed_in!
    update!(sign_in_count: sign_in_count + 1, last_sign_in_at: Time.current)
  end

  def sign_out_everywhere! = update!(signed_out_at: Time.current)

  def display_name = name.presence || email.split("@").first
end
