# Emails to the site owner: a test from 系统设置 → 邮件, and owner feedback notices.
class AdminMailer < ApplicationMailer
  layout false

  def test_email(to)
    @sent_at = Time.current
    mail(to: to, subject: "RisingSites 测试邮件")
  end

  def owner_feedback(claim)
    @claim = claim
    to = Setting.get("mail.notify_to").presence or return
    mail(to: to, subject: "站长反馈：#{claim.site.domain}")
  end
end
