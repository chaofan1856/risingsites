# One run of an automatic update (AutoUpdate), kept so the console can show what happened.
class UpdateRun < ApplicationRecord
  KINDS = %w[weekly lists monthly].freeze
  STATUSES = %w[requested running done failed].freeze

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :period, presence: true

  scope :open, -> { where(status: %w[requested running]) }

  # The run in progress; the scheduler does one thing at a time.
  def self.current(kind) = where(kind: kind, status: "running").newest.first
  scope :newest, -> { order(id: :desc) }

  def note(text) = update!(message: [ message, text ].compact_blank.join("；").truncate(250))
end
