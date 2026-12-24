# Someone's paid plan: a subscription as Stripe last told us (Billing.sync), and/or time paid
# for with cryptocurrency (crypto_until, CryptoOrder).
class Membership < ApplicationRecord
  ON = %w[active trialing past_due].freeze # past_due: Stripe is still trying the card
  ENDED = %w[canceled incomplete_expired].freeze
  GRACE = 3.days # in case Stripe's news of a renewal is late

  belongs_to :user

  scope :subscribed, -> { where(status: ON) }

  scope :active, -> { subscribed.where("memberships.paid_until IS NULL OR memberships.paid_until > ?", GRACE.ago).or(where("memberships.crypto_until > ?", Time.current)) }

  def subscribed? = status.in?(ON)
  def ended? = status.blank? || status.in?(ENDED)
  def card_active? = subscribed? && (paid_until.nil? || paid_until + GRACE > Time.current)
  def crypto_active? = crypto_until.present? && crypto_until > Time.current
  def active? = card_active? || crypto_active?
  def renews? = card_active? && !cancels
  def ends_at = [ (paid_until if card_active?), crypto_until ].compact.max || paid_until
  def bought? = subscription_id.present? || crypto_until.present?

  def apply!(sub, customer)
    # An old subscription's news must not close a newer one that is running.
    return if subscription_id.present? && sub["id"] != subscription_id && subscribed? && !sub["status"].in?(ON)
    item = sub.dig("items", "data", 0) || {}
    ends = item["current_period_end"] || sub["current_period_end"]
    update!(customer_id: customer, subscription_id: sub["id"], status: sub["status"], interval: item.dig("price", "recurring", "interval"),
            paid_until: (Time.zone.at(ends) if ends), cancels: sub["cancel_at_period_end"] || sub["cancel_at"].present?, synced_at: Time.current)
  end
end
