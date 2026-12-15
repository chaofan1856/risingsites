# The share picture of a monthly report page, one per language: drawn in the console like
# article covers and kept as storage/covers/report-YYYY-MM-<locale>.jpg.
module ReportCover
  module_function

  def name(month, locale) = "report-#{month.strftime("%Y-%m")}-#{locale}"
  def path(month, locale) = ArticleCover.dir.join("#{name(month, locale)}.jpg")

  # The public URL, versioned by the file's time so a redrawn picture isn't served stale.
  def url(month, locale)
    p = path(month, locale)
    "/covers/#{name(month, locale)}.jpg?v=#{p.mtime.to_i}" if p.file?
  end

  def save!(month, locale, data) = ArticleCover.write!(name(month, locale), data)

  # What the console draws for each language: the issue title and its three biggest risers.
  def data_for(report)
    h = ApplicationController.helpers
    risers = report.risers(3)
    I18n.available_locales.map do |l|
      I18n.with_locale(l) do
        { locale: l, title: I18n.t("monthly.issue_title", month: h.month_label(report.month)), brand: I18n.t("brand_full"),
          subtitle: [I18n.t("monthly.issue", n: report.issue), I18n.t("monthly.risers_title")].join(" · "),
          kicker: I18n.t("monthly.title"), growth_label: I18n.t("site.change_1m"),
          sites: risers.map { |e| { domain: e.site.domain, growth: e.growth && h.pct_text(e.growth), up: e.growth.to_f >= 0 } } }
      end
    end
  end
end
