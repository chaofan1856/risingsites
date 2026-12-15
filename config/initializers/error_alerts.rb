# Unhandled errors in production email the owner (see ErrorAlert).
Rails.application.config.after_initialize do
  Rails.error.subscribe(ErrorAlert.new) if Rails.env.production?
end
