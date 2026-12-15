# Embeddable SVG badge showing a site's rank and estimated monthly visits.
#   /badge/example.com                          English, dark, global rank (the original badge)
#   ?lang=zh|en|ja|ko|ru|es                      language of the text
#   ?style=light                                 for light backgrounds
#   ?show=growth                                 3-month change instead of rank
#   ?show=category                               rank within its category
class BadgesController < ActionController::Base
  LANGS = %w[zh en ja ko ru es].freeze
  SHOWS = %w[rank growth category].freeze
  STYLES = {
    "dark" => { left_bg: "#131a3a", right_bg: "#1f3fd1", left_ink: "#fff", right_ink: "#fff", border: nil, dot: "#f26a1b" },
    "light" => { left_bg: "#e8eefc", right_bg: "#ffffff", left_ink: "#1f3fd1", right_ink: "#1d2433", border: "#c9d3ea", dot: "#f26a1b" }
  }.freeze

  def show
    lang = params[:lang].presence_in(LANGS) || "en"
    style = STYLES.fetch(params[:style].to_s, STYLES["dark"])
    site = Site.visible.find_by(domain: params[:id].to_s.downcase)
    left, right = I18n.with_locale(lang) { [ I18n.t("badge.brand"), text_for(site, params[:show].presence_in(SHOWS) || "rank") ] }
    expires_in 12.hours, public: true
    render plain: svg(left, right, style), content_type: "image/svg+xml"
  end

  private

  def helpers = ApplicationController.helpers

  def text_for(site, show)
    return I18n.t("badge.not_ranked") unless site
    rank = "##{helpers.number_with_delimiter(site.latest_rank)}"
    case show
    when "growth"
      g = site.growth_3m
      return text_for(site, "rank") unless g
      I18n.t("badge.growth", pct: "#{g.negative? ? "−" : "+"}#{helpers.number_with_delimiter((g.abs * 100).round)}%")
    when "category"
      pos = site.category_rank
      return text_for(site, "rank") unless pos && site.category.present? && site.category != "other"
      I18n.t("badge.category", rank: "##{helpers.number_with_delimiter(pos)}", category: I18n.t("categories.#{site.category}"))
    else
      I18n.t("badge.rank", rank: rank, visits: helpers.compact_number(site.latest_visits))
    end
  end

  # Rough text width at 11px: CJK glyphs are about twice as wide as Latin ones.
  def width(text) = text.each_char.sum { |c| c.ord >= 0x2E80 ? 11.2 : 6.7 }

  def svg(left, right, s)
    lw = (width(left) + 30).round
    rw = (width(right) + 20).round
    w = lw + rw
    esc = ->(t) { ERB::Util.html_escape(t) }
    border = s[:border] ? %(<rect x=".5" y=".5" width="#{w - 1}" height="21" rx="4.5" fill="none" stroke="#{s[:border]}"/>) : ""
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" width="#{w}" height="22" viewBox="0 0 #{w} 22" role="img" aria-label="#{esc.(left)}: #{esc.(right)}">
        <title>#{esc.(left)}: #{esc.(right)} (estimate)</title>
        <clipPath id="r"><rect width="#{w}" height="22" rx="5"/></clipPath>
        <g clip-path="url(#r)">
          <rect width="#{lw}" height="22" fill="#{s[:left_bg]}"/>
          <rect x="#{lw}" width="#{rw}" height="22" fill="#{s[:right_bg]}"/>
        </g>
        #{border}
        <path d="M8 15 L11.5 11.5 L13.5 13.5 L17 9" stroke="#{s[:left_ink]}" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
        <circle cx="17" cy="9" r="1.6" fill="#{s[:dot]}"/>
        <g font-family="Verdana,'DejaVu Sans','PingFang SC','Hiragino Sans','Apple SD Gothic Neo','Microsoft YaHei','Noto Sans CJK SC',sans-serif" font-size="11">
          <text x="23" y="15" fill="#{s[:left_ink]}">#{esc.(left)}</text>
          <text x="#{lw + 10}" y="15" fill="#{s[:right_ink]}">#{esc.(right)}</text>
        </g>
      </svg>
    SVG
  end
end
