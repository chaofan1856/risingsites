# Something that changed on a watched site. details: { from:, to: } or { added:, removed: }.
class SiteChange < ApplicationRecord
  KINDS = %w[down up title description payment layout].freeze
  belongs_to :site
  validates :kind, inclusion: { in: KINDS }
  scope :newest, -> { order(id: :desc) }
end
