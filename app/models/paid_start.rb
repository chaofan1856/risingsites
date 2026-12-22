# A site that began loading a payment service on its homepage (PaymentRadar).
class PaidStart < ApplicationRecord
  belongs_to :site
  scope :newest, -> { order(id: :desc) }
  scope :showable, -> { joins(:site).merge(Site.visible) }
end
