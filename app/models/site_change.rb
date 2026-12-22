# Something that changed on a watched site. details: { from:, to: } or { added:, removed: } (prices: also url:)
# or, for pages, { count:, urls: }.
class SiteChange < ApplicationRecord
  KINDS = %w[down up title description payment prices tech pages layout].freeze
  # What people choose from when they pick which alerts to get by email (User#muted_alerts).
  ALERTS = { "prices" => %w[prices], "status" => %w[down up], "pages" => %w[pages], "content" => %w[title description],
             "design" => %w[layout], "payment" => %w[payment], "tech" => %w[tech] }.freeze
  belongs_to :site
  validates :kind, inclusion: { in: KINDS }
  scope :newest, -> { order(id: :desc) }
end
