# The weekly post, in the same channels and with the same rules as the monthly one.
class WeeklySocial < MonthlySocial
  def initialize(report = nil, locale: Setting.get("social.locale"))
    @report = report || WeeklyReport.newest.first or raise Error, "还没有周报"
    @locale = locale.to_s.presence_in(Setting::LOCALES) || "zh"
  end

  def kind = "weekly"
  def month = report.week # SocialPost keeps the issue's date here

  def telegram_text
    I18n.with_locale(locale) do
      stats = report.stats
      lines = [ "<b>#{esc t("weekly.tg_title", from: h.date_label(report.prev_week), to: h.date_label(report.week))}</b>",
                esc(t("weekly.tg_stats", up: h.number_with_delimiter(stats[:up]), down: h.number_with_delimiter(stats[:down]))), "" ]
      if (risers = report.risers(5)).any?
        lines << "<b>#{esc t("weekly.risers_title")}</b>"
        risers.each_with_index do |e, i|
          lines << %(#{i + 1}. <a href="#{esc site_link(e.site.domain)}">#{esc e.site.domain}</a>  #{pct(e.growth)} · #{esc t("mail.per_month", n: h.compact_number(e.visits))})
        end
        lines << ""
      end
      lines << %(<a href="#{esc report_link}">#{esc t("weekly.read")}</a>)
      lines.join("\n")
    end
  end

  private

  def x_head = t("weekly.x_head", to: h.date_label(report.week))
  def x_plain = t("weekly.x_plain", to: h.date_label(report.week))
  def report_link = routes.weekly_report_url(week: report.to_param, **url_options)
end
