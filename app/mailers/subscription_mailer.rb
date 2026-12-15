# Emails for the monthly report. Each one is written in the language the person signed up in.
class SubscriptionMailer < ApplicationMailer
  def confirm(subscriber)
    @sub = subscriber
    I18n.with_locale(subscriber.locale) do
      @url = confirm_subscription_url(token: subscriber.generate_token_for(:confirm), locale: url_locale)
      mail to: subscriber.email, subject: t("mail.confirm_subject")
    end
  end

  def monthly(subscriber, report)
    @sub = subscriber
    @report = report
    I18n.with_locale(subscriber.locale) do
      @stats = report.stats
      @risers = report.risers(5)
      @newcomers = report.newcomers(5)
      @report_url = report_url(month: report.to_param, locale: url_locale)
      @unsubscribe_url = unsubscribe_url(token: subscriber.generate_token_for(:unsubscribe), locale: url_locale)
      # One-click unsubscribe in Gmail, Outlook, Apple Mail (RFC 8058).
      headers["List-Unsubscribe"] = "<#{@unsubscribe_url}>"
      headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"
      mail to: subscriber.email, subject: t("mail.monthly_subject", month: ApplicationController.helpers.month_label(report.month),
                                                                      leader: @risers.first&.site&.domain.to_s)
    end
  end

  private

  def url_locale = I18n.locale == I18n.default_locale ? nil : I18n.locale
end
