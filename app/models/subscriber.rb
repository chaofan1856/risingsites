# Someone who gets the monthly report by email (double opt-in: nothing is sent until they
# click the link in the confirmation email).
class Subscriber < ApplicationRecord
  EMAIL = /\A[^@\s]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,24}\z/i
  PER_HOUR = 5                 # sign-ups one visitor may make
  RESEND_AFTER = 10.minutes    # repeated sign-ups don't flood someone's inbox

  normalizes :email, with: ->(e) { e.to_s.strip.downcase }
  validates :email, presence: true, length: { maximum: 254 }, format: { with: EMAIL }, uniqueness: true
  validates :locale, inclusion: { in: %w[zh en ja ko ru es] }

  # Links in the emails. Confirming stops working once used or after 3 days; the
  # unsubscribe link keeps working until the person has unsubscribed.
  generates_token_for(:confirm, expires_in: 3.days) { confirmed_at }
  generates_token_for(:unsubscribe) { unsubscribed_at }

  scope :active, -> { where.not(confirmed_at: nil).where(unsubscribed_at: nil) }

  def active? = confirmed_at.present? && unsubscribed_at.nil?

  # Sign up, or sign up again after unsubscribing. Returns the subscriber, or nil if the
  # address is invalid. Sends the confirmation email when one is due.
  def self.sign_up(email, locale)
    sub = find_or_initialize_by(email: email.to_s.strip.downcase)
    sub.locale = locale
    if sub.unsubscribed_at
      sub.unsubscribed_at = nil
      sub.confirmed_at = nil
    end
    return nil unless sub.save
    if !sub.active? && (sub.confirm_sent_at.nil? || sub.confirm_sent_at < RESEND_AFTER.ago)
      SubscriptionMailer.confirm(sub).deliver_now
      sub.update_column(:confirm_sent_at, Time.current)
    end
    sub
  end

  def confirm! = update!(confirmed_at: Time.current)
  def unsubscribe! = update!(unsubscribed_at: Time.current)
end
