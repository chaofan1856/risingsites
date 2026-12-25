# A cover picture for an article: drawn in the console's browser (where fonts for every
# language are at hand), uploaded as a JPEG and kept in storage/covers.
module ArticleCover
  MAX_BYTES = 2.megabytes
  STAMPED = %r{\A/covers/[a-z0-9-]+-a([0-9a-f]{8})[0-9a-f]{4}\.jpg\z}
  module_function

  def dir = Rails.root.join(ENV.fetch("COVERS_DIR", "storage/covers"))

  # data: the JPEG, base64 (a data: URL is fine). Returns the new cover_url or raises ArgumentError.
  def save!(article, data)
    name = "#{article.slug}-#{article.locale}-a#{stamp(article)}#{SecureRandom.hex(2)}"
    write!(name, data)
    remove(article.cover_url)
    "/covers/#{name}.jpg"
  end

  # What the picture shows, in short: it is in the file name, so a cover drawn for an older title is noticed.
  def stamp(article) = Digest::SHA256.hexdigest([ article.title, *ArticleMarkdown.domains_in(article.body).first(3) ].join("\n"))[0, 8]

  # Public (or scheduled) articles without a cover, or with one of ours that shows an older title
  # or other sites. Covers from before the stamp, and other addresses, are left alone.
  def due
    Article.where.not(published_at: nil).order(id: :desc).select do |a|
      a.cover_url.blank? || ((old = a.cover_url[STAMPED, 1]) && old != stamp(a))
    end
  end

  # Checks the uploaded JPEG (base64 or a data: URL) and stores it as storage/covers/<name>.jpg.
  def write!(name, data)
    bytes = Base64.strict_decode64(data.to_s.sub(%r{\Adata:image/jpeg;base64,}, "")) rescue raise(ArgumentError, "图片数据不对")
    raise ArgumentError, "图片太大了（最多 2 MB）" if bytes.bytesize > MAX_BYTES
    raise ArgumentError, "只支持 JPEG 图片" unless bytes.start_with?("\xFF\xD8\xFF".b)
    FileUtils.mkdir_p(dir)
    path = dir.join("#{name}.jpg")
    File.binwrite("#{path}.part", bytes)
    File.rename("#{path}.part", path)
    path
  end

  # Deletes a cover file this module made (other cover URLs are left alone).
  def remove(url)
    name = url.to_s[%r{\A/covers/([a-z0-9-]+)\.jpg\z}, 1] or return
    FileUtils.rm_f(dir.join("#{name}.jpg"))
  end

  # What the console draws: the title, a small kicker and up to three sites from the body.
  def data_for(article)
    I18n.with_locale(article.locale) do
      h = ApplicationController.helpers
      domains = ArticleMarkdown.domains_in(article.body).first(3)
      sites = Site.visible.where(domain: domains).includes(:monthly_ranks).index_by(&:domain)
      { title: article.title, brand: I18n.t("brand_full"), kicker: I18n.t("articles.title"), growth_label: I18n.t("site.change_1m"),
        sites: domains.filter_map { |d| (s = sites[d]) && { domain: d, growth: (g = s.change_over(1)) && h.pct_text(g), up: g.to_f >= 0 } } }
    end
  end
end
