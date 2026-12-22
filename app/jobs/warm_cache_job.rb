# New figures in the background, where no scheduler container does it (development).
class WarmCacheJob < ApplicationJob
  def perform = StatsCache.refresh!(log: ->(m) { Rails.logger.info("[cache] #{m}") })
end
