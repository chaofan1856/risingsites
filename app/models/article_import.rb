# Articles written as files, kept in the repository: db/articles/<slug>/<locale>.md, each
# starting with a front matter block:
#   ---
#   title: "…"
#   summary: "…"
#   published_at: 2026-12-20 08:00   (optional; default: the moment it is imported)
#   ---
#   body in ArticleMarkdown
# The deploy runs `bin/rails articles:import`. Only articles that are not in the database
# yet (same slug and language) are created, so an article edited or deleted in the admin
# stays as the admin left it.
module ArticleImport
  module_function

  def dir = Rails.root.join("db/articles")

  # Returns [created, skipped, failed] counts; failures are logged and don't stop the rest.
  def run(root = dir, out: $stdout)
    created = skipped = failed = 0
    Dir.glob(File.join(root, "*", "*.md")).sort.each do |path|
      slug = File.basename(File.dirname(path))
      locale = File.basename(path, ".md")
      if Article.exists?(slug: slug, locale: locale)
        skipped += 1
        next
      end
      meta, body = parse(File.read(path))
      article = Article.new(slug: slug, locale: locale, title: meta["title"], summary: meta["summary"],
                            body: body, published_at: meta["published_at"] || Time.current)
      if article.save
        created += 1
        out.puts "created #{locale}/#{slug}"
      else
        failed += 1
        out.puts "FAILED #{locale}/#{slug}: #{article.errors.full_messages.join(', ')}"
      end
    end
    out.puts "articles: #{created} created, #{skipped} already there, #{failed} failed"
    [ created, skipped, failed ]
  end

  def parse(text)
    text = text.gsub("\r\n", "\n")
    m = text.match(/\A---\n(.*?)\n---\n(.*)\z/m) or return [ {}, text.strip ]
    meta = YAML.safe_load(m[1], permitted_classes: [ Date, Time ]) || {}
    [ meta.transform_keys(&:to_s), m[2].strip ]
  end
end
