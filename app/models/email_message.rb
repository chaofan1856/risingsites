# One email the site sent (or tried to), shown in the admin's mail log. Bodies are not kept:
# confirmation and report emails carry private links.
class EmailMessage < ApplicationRecord
  STATUSES = %w[sending sent failed logged].freeze
  validates :status, inclusion: { in: STATUSES }
  scope :newest, -> { order(created_at: :desc, id: :desc) }
end
