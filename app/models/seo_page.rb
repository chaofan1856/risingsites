# Title, description or noindex for one page, matched on the exact path (with its language prefix).
class SeoPage < ApplicationRecord
  normalizes :path, with: ->(p) { p.strip.sub(%r{(?<=.)/+\z}, "") }
  validates :path, presence: { message: "请填写页面路径" }, uniqueness: { message: "这个页面已经设置过了" },
                   format: { with: %r{\A/\S*\z}, message: "路径以 / 开头，不能有空格" }
  validates :title, length: { maximum: 120, message: "标题最多 120 个字符" }
  validates :description, length: { maximum: 300, message: "描述最多 300 个字符" }

  def self.for(path)
    Rails.cache.fetch(["seo-page", path, maximum(:updated_at).to_i]) { find_by(path: path.to_s.sub(%r{(?<=.)/+\z}, "")) }
  end
end
