# How many visitors went from the domain check to each registrar, per day (后台 → 系统设置 → 推广链接).
class AffiliateClick < ApplicationRecord
  def self.record!(registrar)
    upsert({ day: Date.current, registrar: registrar, clicks: 1 }, unique_by: %i[day registrar],
           on_duplicate: Arel.sql("clicks = affiliate_clicks.clicks + 1"))
  end

  # { "namecheap" => { 7 => n, 30 => n }, … } for every registrar.
  def self.totals
    rows = where(day: (Date.current - 29)..).pluck(:registrar, :day, :clicks)
    Registrars::LIST.keys.to_h do |key|
      mine = rows.select { |r, _, _| r == key }
      [key, { 7 => mine.select { |_, d, _| d > Date.current - 7 }.sum(&:last), 30 => mine.sum(&:last) }]
    end
  end
end
