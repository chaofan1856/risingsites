# One post to the site's Telegram channel or X account (see MonthlySocial and WeeklySocial).
class SocialPost < ApplicationRecord
  CHANNELS = %w[telegram x].freeze
  STATUSES = %w[sending sent failed].freeze

  validates :channel, inclusion: { in: CHANNELS }
  validates :status, inclusion: { in: STATUSES }
  validates :body, :month, :locale, presence: true

  scope :sent, -> { where(status: "sent") }
end
