# CacheWarmer in the background, after the admin clears the cache.
class WarmCacheJob < ApplicationJob
  def perform = CacheWarmer.run(log: ->(m) { Rails.logger.info("[cache] #{m}") })
end
