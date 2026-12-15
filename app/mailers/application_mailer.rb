class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM", "RisingSites <report@risingsites.com>") }
  layout "mailer"
  helper :application, :icon
end
