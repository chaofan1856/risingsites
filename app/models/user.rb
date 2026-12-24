# A visitor account (email + their own password, or Google) that unlocks full boards, the whole
# history of a site and CSV downloads. Passwords are stored only as bcrypt hashes.
class User < ApplicationRecord
  has_one :membership, dependent: :destroy
  has_many :crypto_orders, dependent: :nullify
  generates_token_for(:stop_alerts)
  has_many :watches, dependent: :destroy

  EMAIL = /\A[^@\s]+@[^@\s]+\.[^@\s]+\z/
  PASSWORD_MIN = 8
  RESET_TTL = 30.minutes
  RESEND_AFTER = 1.minute
  COOKIE = :rs_user

  # Google accounts may have no password, so the length check is our own.
  has_secure_password validations: false, reset_token: { expires_in: RESET_TTL }

  normalizes :email, with: ->(e) { e.to_s.strip.downcase }
  validates :email, presence: true, uniqueness: true, format: { with: EMAIL }, length: { maximum: 254 }
  validates :locale, inclusion: { in: Setting::LOCALES }
  validates :password, length: { minimum: PASSWORD_MIN, maximum: 72 }, allow_nil: true
  validates :password, presence: true, on: :signup

  # The cookie that keeps someone signed in; "sign out everywhere" and a new password change it.
  generates_token_for(:cookie, expires_in: 1.year) { [signed_out_at&.to_i, password_salt&.last(10)] }

  # The account for an email and password, or nil. Runs bcrypt even for unknown emails so the
  # answer takes the same time either way.
  def self.authenticate(email, password)
    authenticate_by(email: email.to_s.strip.downcase, password: password.to_s)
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

  # Emails a link to choose a new password, unless one went out a moment ago.
  def send_password_reset(locale)
    return if reset_sent_at && reset_sent_at > RESEND_AFTER.ago
    UserMailer.password_reset(self, locale).deliver_now
    update_column(:reset_sent_at, Time.current)
  end

  def member? = membership&.active? || false

  # Deletes the account. The plan is ended at Stripe first; if that fails, so does this,
  # so nobody is charged for an account that is gone.
  def close!
    Billing.cancel_now!(membership) if membership
    destroy!
  end

  def password? = password_digest.present?

  def signed_in!
    update!(sign_in_count: sign_in_count + 1, last_sign_in_at: Time.current)
  end

  def sign_out_everywhere! = update!(signed_out_at: Time.current)

  def display_name = name.presence || email.split("@").first
end
