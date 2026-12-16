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

  # Public monthly prices, set in the admin (广告位 → 公开价格).
  CURRENCIES = { "USD" => "$", "CNY" => "¥", "EUR" => "€" }.freeze
  MAX_PRICE = 1_000_000

  def self.currency = Setting.get("ads.currency").presence_in(CURRENCIES.keys) || "USD"

  # The slot's monthly price as a whole number, or nil when it is quoted on request.
  def self.price(slot)
    v = Setting.get("ads.price_#{slot}").to_s.strip
    v.match?(/\A\d{1,7}\z/) && v.to_i.between?(1, MAX_PRICE) ? v.to_i : nil
  end

  def self.price_text(slot)
    p = price(slot) or return
    "#{CURRENCIES[currency]}#{ActiveSupport::NumberHelper.number_to_delimited(p)}"
  end

  # The last day the slot is booked: the latest end of its live and upcoming ads.
  # :open when a live ad has no end date, nil when it is free now.
  def self.booked_until(slot, today = Date.current)
    ads = Ad.where(slot: slot.to_s, enabled: true).where("ends_on IS NULL OR ends_on >= ?", today).pluck(:starts_on, :ends_on)
    return nil unless ads.any? { |s, _| s.nil? || s <= today }
    ads.any? { |_, e| e.nil? } ? :open : ads.map(&:last).max
  end

  # One live ad for the slot, or nil to show the placeholder.
  def self.pick(slot, locale: I18n.locale)
    a = Array(live[slot.to_s]).sample or return
    text = ->(h) { h.to_h[locale.to_s].presence || h.to_h["en"].presence || h.to_h["zh"].presence || h.to_h.values.compact_blank.first }
    Pick.new(id: a["id"], advertiser: a["advertiser"], title: text.(a["title"]), body: text.(a["body"]), url: a["url"])
  end
end
