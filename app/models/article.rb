# An article in one language (see ArticleMarkdown for the body format). Shown at
# /articles/:slug once published_at has passed; translations share the slug.
class Article < ApplicationRecord
  SLUG = /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/

  validates :locale, inclusion: { in: Setting::LOCALES, message: "请选择语言" }
  validates :slug, format: { with: SLUG, message: "只能用小写字母、数字和连字符，例如 ai-tools-2026" }, length: { maximum: 80, message: "网址名最多 80 个字符" },
                   uniqueness: { scope: :locale, message: "这个语言下已经有同名文章" }
  validates :title, presence: { message: "请填写标题" }, length: { maximum: 120, message: "标题最多 120 个字符" }
  validates :summary, length: { maximum: 300, message: "摘要最多 300 个字符" }
  validates :body, presence: { message: "请填写正文" }, length: { maximum: 100_000, message: "正文太长了（最多 10 万字符）" }
  validates :cover_url, format: { with: %r{\A(https://\S+|/\S*)\z}, message: "封面图需要是 https:// 开头的完整网址" }, allow_blank: true

  normalizes :slug, with: ->(s) { s.to_s.strip.downcase }
  normalizes :cover_url, with: ->(s) { s.to_s.strip.presence }

  scope :published, -> { where.not(published_at: nil).where(published_at: ..Time.current) }
  scope :newest, -> { order(published_at: :desc, id: :desc) }

  def published? = published_at.present? && published_at <= Time.current
  def status = published_at.nil? ? "draft" : (published? ? "published" : "scheduled")

  # Languages this article is published in (itself included when published).
  def published_locales = Article.published.where(slug: slug).pluck(:locale)

  # Roughly: 500 CJK characters or 220 words a minute.
  def reading_minutes
    cjk = body.scan(/[぀-ヿ㐀-鿿가-힯]/).size
    words = body.gsub(/[぀-ヿ㐀-鿿가-힯]/, " ").split.size
    [ (cjk / 500.0 + words / 220.0).ceil, 1 ].max
  end
end
