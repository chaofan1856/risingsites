# Writes the month's data story as a draft article in every site language: the fastest
# risers, the best new entries and how each category did, with {{site}} cards. Nothing is
# published: an editor reads it in the console (文章), adds a line of their own if they
# like, and publishes. Run by bin/monthly after the import, or from the console.
class MonthlyArticleDraft
  RISERS = 5
  NEWCOMERS = 3

  def self.slug(month) = "rising-sites-#{month.strftime("%Y-%m")}"

  def initialize(month = DataMonth.current)
    @report = MonthlyReport.new(month)
    @month = month
  end

  def slug = self.class.slug(@month)

  # Creates the missing drafts; existing ones (edited or not) are left alone.
  # Returns the locales written.
  def create!
    return [] if @report.first_issue?
    done = Article.where(slug: slug).pluck(:locale)
    (Setting::LOCALES - done).each { |l| Article.create!(build(l).merge(locale: l, slug: slug, published_at: nil)) }
      .then { Setting::LOCALES - done }
  end

  def build(locale)
    I18n.with_locale(locale) do
      st = @report.stats
      risers = @report.risers(RISERS)
      lead = risers.first
      month = month_name
      title = lead ? t(:title, month: month, leader: lead.site.domain) : t(:title_plain, month: month)
      { title: title.truncate(120),
        summary: t(:summary, month: month, sites: num(st[:sites]), up: num(st[:up]), down: num(st[:down])).truncate(300),
        body: body(st, risers, month) }
    end
  end

  private

  def body(st, risers, month)
    out = [t(:intro, month: month, sites: num(st[:sites]), visits: h.compact_number(st[:visits]))]
    if (points = highlights).any?
      out << "## #{I18n.t("monthly.hl.title")}" << points.map { |p| "- #{p}" }.join("\n")
    end
    if risers.any?
      out << "## #{t(:h_risers)}" << t(:risers_lead, n: risers.size)
      risers.each_with_index do |e, i|
        out << "### #{i + 1}. #{label(e.site)}"
        out << t(:riser_line, rank: num(e.rank), visits: h.compact_number(e.visits), g: h.pct_text(e.growth))
        out << "{{site #{e.site.domain}}}"
      end
    end
    fresh = @report.newcomers(NEWCOMERS)
    if fresh.any?
      out << "## #{t(:h_new)}" << t(:new_lead, count: num(st[:newcomers]))
      fresh.each do |e|
        out << "### #{label(e.site)}" << t(:new_line, rank: num(e.rank), visits: h.compact_number(e.visits)) << "{{site #{e.site.domain}}}"
      end
    end
    cats = @report.categories.select { |c| c[:growth] && c[:count] >= 10 && c[:key] != "other" }
    if cats.size >= 2
      out << "## #{t(:h_cats)}" << t(:cats_lead)
      out << cats.map { |c|
        args = { cat: h.category_label(c[:key]), g: h.pct_text(c[:growth]) }
        "- " + (c[:leader] ? t(:cat_line, **args, leader: c[:leader].site.domain) : t(:cat_line_plain, **args))
      }.join("\n")
    end
    out << "## #{t(:h_data)}" << t(:data, month: month, methodology: url.methodology_path(**loc), report: url.report_path(month: @report.to_param, **loc))
    out.join("\n\n")
  end

  # The report's key points, worded without links.
  def highlights
    @report.highlights.map do |key, v|
      case key
      when :mood_up, :mood_down then I18n.t("monthly.hl.#{key}", p: v[:p])
      when :cat_best, :cat_worst then I18n.t("monthly.hl.#{key}", cat: h.category_label(v[:cat]), g: h.pct_text(v[:g]))
      when :top10_in then I18n.t("monthly.hl.top10_in", list: v[:domains].join(%i[zh ja].include?(I18n.locale) ? "、" : ", "))
      when :newcomer then I18n.t("monthly.hl.newcomer", count: num(v[:count]), domain: v[:domain], rank: num(v[:rank]))
      end
    end.compact
  end

  def label(site)
    name = site.name.to_s.strip
    name.present? && name.downcase != site.domain ? "#{name.truncate(50)} (#{site.domain})" : site.domain
  end

  def month_name = t(:month_fmt, month: I18n.t("auto_article.months")[@month.month - 1], year: @month.year)
  def t(key, **args) = I18n.t("auto_article.#{key}", **args)
  def num(n) = h.number_with_delimiter(n)
  def h = ApplicationController.helpers
  def url = Rails.application.routes.url_helpers
  def loc = I18n.locale == I18n.default_locale ? {} : { locale: I18n.locale }
end
