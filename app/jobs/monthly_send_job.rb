class MonthlySendJob < ApplicationJob
  def perform
    key = "monthly-send-running"
    return if Rails.cache.read(key)
    Rails.cache.write(key, true, expires_in: 2.hours)
    MonthlySend.new.deliver(log: ->(m) { Rails.logger.warn("[monthly] #{m}") })
  ensure
    Rails.cache.delete(key)
  end
end
