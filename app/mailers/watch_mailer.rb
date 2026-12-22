# To a member: what changed on the sites they watch, one email for everything new.
class WatchMailer < ApplicationMailer
  helper :watches
  MAX = 40

  def changes(user, changes)
    @groups = changes.last(MAX).group_by(&:site)
    @locale = user.locale.to_s
    I18n.with_locale(@locale) do
      @url = watches_url(locale: (@locale unless @locale == I18n.default_locale.to_s))
      subject = @groups.one? ? t("member.mail.subject_one", domain: @groups.keys.first.domain) : t("member.mail.subject_many", n: @groups.size)
      mail to: user.email, subject: subject
    end
  end
end
