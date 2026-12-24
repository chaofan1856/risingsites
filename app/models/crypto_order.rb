# One payment with cryptocurrency, made on NOWPayments' page (CryptoBilling).
class CryptoOrder < ApplicationRecord
  OVER = %w[finished failed refunded expired].freeze # nothing more will happen to the payment
  LENGTHS = { "month" => 1.month, "year" => 1.year }.freeze

  belongs_to :user, optional: true
  before_validation(on: :create) { self.token ||= "rs#{SecureRandom.hex(12)}" }
  validates :interval, inclusion: { in: LENGTHS.keys }

  scope :started, -> { where.not(status: %w[new waiting]).or(where(review: true)) }
  scope :waiting, -> { where(credited_at: nil, created_at: 14.days.ago..).where.not(payment_id: nil).where.not(status: OVER) }

  def credited? = credited_at.present?
  def short? = status == "partially_paid" && !credited?

  # Adds the time paid for, once per order. It starts when what the person already has ends.
  def credit!
    with_lock do
      next false if credited? || user.nil?
      membership = Membership.create_or_find_by!(user: user)
      membership.with_lock do
        from = [ Time.current, membership.crypto_until, (membership.paid_until if membership.subscribed?) ].compact.max
        membership.update!(crypto_until: from + LENGTHS.fetch(interval))
      end
      update!(credited_at: Time.current)
    end
  end
end
