# Emails the notify address (后台 → 系统设置 → 邮件) when the site hits an unhandled error in
# production. At most one email per error class and place every 30 minutes, so a broken page
# under traffic sends one email, not thousands.
class ErrorAlert
  QUIET_FOR = 30.minutes
  IGNORE = %w[ActionController::RoutingError ActiveRecord::RecordNotFound ActionController::BadRequest
              ActionController::InvalidAuthenticityToken ActionDispatch::Http::MimeNegotiation::InvalidType].freeze

  def report(error, handled:, severity:, context:, source: nil)
    return if handled || IGNORE.include?(error.class.name)
    place = error.backtrace&.find { |l| l.include?("/app/") }.to_s.sub(Rails.root.to_s + "/", "")
    key = "error-alert:#{error.class}:#{place}"
    return unless Rails.cache.write(key, true, expires_in: QUIET_FOR, unless_exist: true)
    details = [ "#{error.class}: #{error.message}".first(500), ("位置：#{place}" if place.present?), ("来源：#{source}" if source),
                (error.backtrace || []).first(12).join("\n") ].compact.join("\n\n")
    AdminMailer.alert("网站出错：#{error.class}", details).deliver_later
  rescue StandardError => e
    Rails.logger.warn("[error-alert] #{e.class}: #{e.message}") # never fail because of the alert
  end
end
