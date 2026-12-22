# What a watched site looked like last time, to compare with the next look (SiteWatcher).
class SiteCheck < ApplicationRecord
  EVERY = 23.hours
  RETRY = 50.minutes # sooner, to confirm something that looks changed or down
  RETRIES = 2        # then back to once a day: some pages differ at every visit
  belongs_to :site

  def due?(now = Time.current)
    checked_at.nil? || checked_at < (pending.present? && pending["tries"].to_i <= RETRIES || (failures.positive? && down_since.nil?) ? RETRY : EVERY).before(now)
  end
end
