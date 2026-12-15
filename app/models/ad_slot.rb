# Directly sold ads, read from config/ads.yml. No third-party ad code is loaded.
class AdSlot
  # Where each slot sits and how it looks, in the order the advertise page lists them.
  FORMATS = { home_side: "card", board_inline: "banner", site_side: "card", category_side: "card",
              search_inline: "banner", compare_inline: "banner", tld_inline: "banner" }.freeze

  Ad = Struct.new(:id, :advertiser, :title, :body, :url, keyword_init: true)

  def self.config
    @config = nil if Rails.env.development?
    @config ||= (YAML.load_file(Rails.root.join("config/ads.yml"), permitted_classes: [Date]) || {}).fetch("slots", {}) || {}
  end

  def self.booked?(slot) = !pick(slot).nil?

  # One live ad for the slot, or nil to show the placeholder.
  def self.pick(slot, locale: I18n.locale, today: Date.current)
    live = Array(config[slot.to_s]).select do |a|
      (a["starts_on"].nil? || a["starts_on"] <= today) && (a["ends_on"].nil? || a["ends_on"] >= today) && a["url"].to_s.start_with?("https://")
    end
    a = live.sample or return
    pick_text = ->(v) { v.is_a?(Hash) ? (v[locale.to_s] || v["en"] || v["zh"] || v.values.first) : v }
    Ad.new(id: a["id"], advertiser: a["advertiser"], title: pick_text.(a["title"]), body: pick_text.(a["body"]), url: a["url"])
  end
end
