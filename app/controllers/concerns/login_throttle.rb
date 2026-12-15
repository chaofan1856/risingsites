# A simple per-hour cap on login, sign-up and reset attempts, counted in the cache.
module LoginThrottle
  private

  def throttled?(name, limit)
    key = ["throttle", name, request.remote_ip, Time.current.strftime("%Y%m%d%H")]
    (Rails.cache.increment(key, 1, expires_in: 1.hour) || 1) > limit
  end
end
