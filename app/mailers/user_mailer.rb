# Account emails, in the language the person was reading in.
class UserMailer < ApplicationMailer
  def password_reset(user, locale)
    @user = user
    I18n.with_locale(locale) do
      @url = edit_password_reset_url(token: user.password_reset_token, locale: (locale unless locale.to_s == I18n.default_locale.to_s))
      mail to: user.email, subject: t("reset.mail_subject")
    end
  end
end
