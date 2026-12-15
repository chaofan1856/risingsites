# Embeddable SVG badge showing a site's rank and estimated monthly visits.
class BadgesController < ActionController::Base
  def show
    site = Site.visible.find_by(domain: params[:id].to_s.downcase)
    right = site ? "##{site.latest_rank.to_s.reverse.scan(/\d{1,3}/).join(",").reverse} · #{short(site.latest_visits)} visits/mo" : "not ranked"
    left = "RisingSites"
    lw = (left.size * 6.6 + 30).round
    rw = (right.size * 6.4 + 20).round
    expires_in 12.hours, public: true
    render plain: svg(left, right, lw, rw), content_type: "image/svg+xml"
  end

  private

  def short(n)
    return "#{(n / 1e9).round(1)}B" if n >= 1e9
    return "#{(n / 1e6).round(1)}M" if n >= 1e6
    return "#{(n / 1e3).round(1)}K" if n >= 1e3
    n.to_s
  end

  def svg(left, right, lw, rw)
    w = lw + rw
    esc = ->(t) { ERB::Util.html_escape(t) }
    <<~SVG
      <svg xmlns="http://www.w3.org/2000/svg" width="#{w}" height="22" viewBox="0 0 #{w} 22" role="img" aria-label="#{esc.(left)}: #{esc.(right)}">
        <title>#{esc.(left)}: #{esc.(right)} (estimate)</title>
        <clipPath id="r"><rect width="#{w}" height="22" rx="5"/></clipPath>
        <g clip-path="url(#r)">
          <rect width="#{lw}" height="22" fill="#131a3a"/>
          <rect x="#{lw}" width="#{rw}" height="22" fill="#1f3fd1"/>
        </g>
        <path d="M8 15 L11.5 11.5 L13.5 13.5 L17 9" stroke="#fff" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round"/>
        <circle cx="17" cy="9" r="1.6" fill="#f26a1b"/>
        <g fill="#fff" font-family="Verdana,DejaVu Sans,sans-serif" font-size="11">
          <text x="23" y="15">#{esc.(left)}</text>
          <text x="#{lw + 10}" y="15">#{esc.(right)}</text>
        </g>
      </svg>
    SVG
  end
end
