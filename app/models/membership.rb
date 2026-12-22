# Someone's paid plan, as Stripe last told us (Billing.sync).
class Membership < ApplicationRecord
  ON = %w[active trialing past_due].freeze # past_due: Stripe is still trying the card
  ENDED = %w[canceled incomplete_expired].freeze
  GRACE = 3.days # in case Stripe's news of a renewal is late

  belongs_to :user

  scope :subscribed, -> { where(status: ON) }

  def subscribed? = status.in?(ON)
  def ended? = status.blank? || status.in?(ENDED)
  def active? = subscribed? && (paid_until.nil? || paid_until + GRACE > Time.current)

  def apply!(sub, customer)
    # An old subscription's news must not close a newer one that is running.
    return if subscription_id.present? && sub["id"] != subscription_id && subscribed? && !sub["status"].in?(ON)
    item = sub.dig("items", "data", 0) || {}
    ends = item["current_period_end"] || sub["current_period_end"]
    update!(customer_id: customer, subscription_id: sub["id"], status: sub["status"], interval: item.dig("price", "recurring", "interval"),
            paid_until: (Time.zone.at(ends) if ends), cancels: sub["cancel_at_period_end"] || sub["cancel_at"].present?, synced_at: Time.current)
  end
end
