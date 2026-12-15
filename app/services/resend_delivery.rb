# Action Mailer delivery method: sends through the Resend API and records each email in the
# admin's mail log (EmailMessage, no bodies). Sender and Reply-To come from 系统设置 → 邮件.
# In development, until an API key is set, emails are written to tmp/mails instead.
class ResendDelivery
  attr_accessor :settings

  def initialize(settings = {})
    @settings = { fallback_dir: (Rails.root.join("tmp/mails").to_s if Rails.env.development?) }.merge(settings)
  end

  def deliver!(mail)
    mail.from = Setting.get("mail.from") if mail.from.blank?
    record = log(mail)
    unless Setting.mail_ready?
      raise ResendClient::Error, "还没有填写 Resend API Key" unless settings[:fallback_dir]
      Mail::FileDelivery.new(location: settings[:fallback_dir]).deliver!(mail)
      return record&.update_columns(status: "logged")
    end
    payload = {
      from: mail[:from].value, to: Array(mail.to), reply_to: Array(mail.reply_to).presence, subject: mail.subject,
      html: (mail.html_part || (mail.mime_type == "text/html" ? mail : nil))&.body&.decoded,
      text: (mail.text_part || (mail.mime_type == "text/plain" ? mail : nil))&.body&.decoded,
      headers: mail.header.fields.select { |f| f.name.start_with?("List-Unsubscribe") }.to_h { |f| [ f.name, f.value ] }.presence
    }.compact
    begin
      result = ResendClient.new.send_email(payload)
    rescue StandardError => e
      record&.update_columns(status: "failed", error: e.message.to_s.first(500))
      raise
    end
    record&.update_columns(status: "sent", provider_id: result["id"])
    result
  end

  private

  def log(mail)
    EmailMessage.create!(kind: mail["X-RS-Kind"]&.value, to_address: Array(mail.to).join(", ").downcase, subject: mail.subject, status: "sending")
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("[mail] log failed: #{e.message}") # never block sending on the log
    nil
  end
end
