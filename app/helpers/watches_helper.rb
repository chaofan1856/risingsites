module WatchesHelper
  # One change as a plain sentence.
  def change_text(change)
    d = change.details
    case change.kind
    when "title", "description"
      key = d["to"].blank? ? "removed" : (d["from"].blank? ? "added" : "changed")
      t("member.change.#{change.kind}_#{key}", from: d["from"], to: d["to"])
    when "payment"
      [ (t("member.change.payment_added", list: d["added"].join(", ")) if d["added"].present?),
        (t("member.change.payment_removed", list: d["removed"].join(", ")) if d["removed"].present?) ].compact.join(" ")
    when "prices"
      t("member.change.prices", added: d["added"].presence&.join(", ") || "—", removed: d["removed"].presence&.join(", ") || "—")
    else t("member.change.#{change.kind}")
    end
  end

  def check_text(check)
    return t("member.state.waiting") if check&.checked_at.nil?
    t("member.state.#{check.status || "checking"}")
  end
end
