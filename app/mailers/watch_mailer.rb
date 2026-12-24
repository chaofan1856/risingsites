# To a member: what changed on the sites they watch, one email for everything new.
class WatchMailer < ApplicationMailer
  helper :watches
  MAX = 40

  def changes(user, changes)
    @groups = changes.last(MAX).group_by(&:site)
    @locale = user.locale.to_s
    I18n.with_locale(@locale) do
      @url = watches_url(locale: (@locale unless @locale == I18n.default_locale.to_s))
      stop_link(user)
      subject = @groups.one? ? t("member.mail.subject_one", domain: @groups.keys.first.domain) : t("member.mail.subject_many", n: @groups.size)
      mail to: user.email, subject: subject
    end
  end

  # Weekly: sites that just started taking payment.
  def paid_starts(user, starts)
    @starts = starts
    locale = user.locale.to_s
    I18n.with_locale(locale) do
      @url = paid_starts_url(locale: (locale unless locale == I18n.default_locale.to_s))
      stop_link(user)
      mail to: user.email, subject: t("member.radar.mail_subject", n: starts.size)
    end
  end

  # Time paid for with cryptocurrency runs out soon. About the plan, so it has no stop link.
  def ending(user, ends_at)
    locale = user.locale.to_s
    I18n.with_locale(locale) do
      @date = ends_at.utc.to_date
      @url = membership_url(locale: (locale unless locale == I18n.default_locale.to_s))
      mail to: user.email, subject: t("member.crypto.mail_subject", date: ApplicationController.helpers.long_date(@date))
    end
  end

  private

  # Stops these emails without signing in; one click in Gmail, Outlook, Apple Mail (RFC 8058).
  def stop_link(user)
    @stop_url = alert_stop_url(token: user.generate_token_for(:stop_alerts), locale: (I18n.locale unless I18n.locale == I18n.default_locale))
    headers["List-Unsubscribe"] = "<#{@stop_url}>"
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
  end
end
