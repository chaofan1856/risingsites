# Directly sold ads, managed in the admin (广告位). No third-party ad code is loaded.
class AdSlot
  # Where each slot sits and how it looks, in the order the advertise page lists them.
  FORMATS = { home_side: "card", board_inline: "banner", site_side: "card", category_side: "card",
              search_inline: "banner", compare_inline: "banner", tld_inline: "banner" }.freeze

  Pick = Struct.new(:id, :advertiser, :title, :body, :url, keyword_init: true)

  # Live ads per slot, cached until an ad changes or the day turns.
  def self.live
    Rails.cache.fetch(Ad.cache_key_now, expires_in: 1.hour) do
      Ad.live.order(:id).map { |a| a.attributes.slice("id", "slot", "advertiser", "title", "body", "url") }.group_by { |a| a["slot"] }
    end
  end

  def self.booked?(slot) = live[slot.to_s].present?

  # One live ad for the slot, or nil to show the placeholder.
  def self.pick(slot, locale: I18n.locale)
    a = Array(live[slot.to_s]).sample or return
    text = ->(h) { h.to_h[locale.to_s].presence || h.to_h["en"].presence || h.to_h["zh"].presence || h.to_h.values.compact_blank.first }
    Pick.new(id: a["id"], advertiser: a["advertiser"], title: text.(a["title"]), body: text.(a["body"]), url: a["url"])
  end
end
