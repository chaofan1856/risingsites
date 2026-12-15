# The login link, in the language the person was reading in.
class UserMailer < ApplicationMailer
  def login(user, locale)
    @user = user
    I18n.with_locale(locale) do
      @url = login_link_url(token: user.generate_token_for(:login), locale: (locale unless locale.to_s == I18n.default_locale.to_s))
      mail to: user.email, subject: t("login.mail_subject")
    end
  end
end
