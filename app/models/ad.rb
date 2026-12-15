# A directly sold ad in one slot (后台 → 广告位). Several live ads in a slot rotate.
class Ad < ApplicationRecord
  validates :slot, inclusion: { in: AdSlot::FORMATS.keys.map(&:to_s), message: "请选择广告位置" }
  validates :advertiser, presence: { message: "请填写广告主" }, length: { maximum: 60, message: "广告主最多 60 个字" }
  validates :url, format: { with: %r{\Ahttps://\S+\z}, message: "落地页必须是 https:// 开头的链接" }
  validate :has_a_title
  validate :dates_in_order

  normalizes :url, :advertiser, with: ->(v) { v.strip }

  scope :live, ->(today = Date.current) {
    where(enabled: true).where("starts_on IS NULL OR starts_on <= ?", today).where("ends_on IS NULL OR ends_on >= ?", today)
  }

  def self.cache_key_now = ["ads", maximum(:updated_at).to_i, count, Date.current]

  def status(today = Date.current)
    return "off" unless enabled
    return "scheduled" if starts_on && starts_on > today
    return "ended" if ends_on && ends_on < today
    "live"
  end

  private

  def has_a_title
    errors.add(:title, "至少填写一种语言的标题") if title.to_h.values.all?(&:blank?)
  end

  def dates_in_order
    errors.add(:ends_on, "结束日期早于开始日期") if starts_on && ends_on && ends_on < starts_on
  end
end
