module WatchesHelper
  # One change as a plain sentence.
  def change_text(change)
    d = change.details
    case change.kind
    when "title", "description"
      key = d["to"].blank? ? "removed" : (d["from"].blank? ? "added" : "changed")
      t("member.change.#{change.kind}_#{key}", from: d["from"], to: d["to"])
    when "payment", "tech"
      [ (t("member.change.#{change.kind}_added", list: d["added"].join(", ")) if d["added"].present?),
        (t("member.change.#{change.kind}_removed", list: d["removed"].join(", ")) if d["removed"].present?) ].compact.join(" ")
    when "prices"
      t("member.change.prices", added: d["added"].presence&.join(", ") || "—", removed: d["removed"].presence&.join(", ") || "—")
    when "pages"
      t("member.change.pages", n: d["count"], list: d["urls"].first(5).map { |u| page_path(u) }.join(", ") + (d["count"] > 5 ? " …" : ""))
    else t("member.change.#{change.kind}")
    end
  end

  # An address without the site's name, readable in any script.
  def page_path(url) = CGI.unescape(url.sub(%r{\Ahttps?://[^/]+}, "").presence || "/").scrub("").truncate(80)

  def check_text(check)
    return t("member.state.waiting") if check&.checked_at.nil?
    t("member.state.#{check.status || "checking"}")
  end
end
