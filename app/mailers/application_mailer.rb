class ApplicationMailer < ActionMailer::Base
  # Sender and Reply-To: 后台 → 系统设置 → 邮件 (or MAIL_FROM).
  default from: -> { Setting.get("mail.from") },
          reply_to: -> { Setting.get("mail.reply_to").presence },
          "X-RS-Kind" => -> { "#{mailer_name.delete_suffix('_mailer')}.#{action_name}" }
  layout "mailer"
  helper :application, :icon
end
