# Emails to the site owner (系统设置 → 邮件 → 通知邮箱): a test, owner feedback, alerts.
class AdminMailer < ApplicationMailer
  layout false

  def test_email(to)
    @sent_at = Time.current
    mail(to: to, subject: "RisingSites 测试邮件")
  end

  # Something broke: the monthly update, or an error on the site (ErrorAlert).
  def alert(subject, details)
    to = Setting.get("mail.notify_to").presence or return
    @details = details
    mail(to: to, subject: "[RisingSites] #{subject}")
  end

  def owner_feedback(claim)
    @claim = claim
    to = Setting.get("mail.notify_to").presence or return
    mail(to: to, subject: "站长反馈：#{claim.site.domain}")
  end
end
