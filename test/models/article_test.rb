require "test_helper"

class ArticleTest < ActiveSupport::TestCase
  test "the body is escaped: no raw HTML, no script links" do
    html = ArticleMarkdown.new("Hi <script>alert(1)</script> **bold** [x](javascript:alert(1)) [ok](https://example.com)\n\n<img src=x onerror=alert(1)>").to_html
    assert_not_includes html, "<script>"
    assert_not_includes html, "<img"
    assert_not_includes html, 'href="javascript'
    assert_includes html, "<strong>bold</strong>"
    assert_includes html, %(<a href="https://example.com" target="_blank" rel="noopener">ok</a>)
  end

  test "headings, lists, quotes, code, images and site cards" do
    md = ArticleMarkdown.new(<<~MD, site_card: ->(d) { "<div class=card>#{d}</div>" })
      ## One
      - a
      - b

      1. first
      > quoted

      ```
      <b>kept as text</b>
      ```
      ![chart](https://example.com/c.png)
      {{site GitHub.com}}
      ### Small
    MD
    html = md.to_html
    assert_includes html, %(<h2 id="s1">One</h2>)
    assert_includes html, "<ul><li>a</li><li>b</li></ul>"
    assert_includes html, "<ol><li>first</li></ol>"
    assert_includes html, "<blockquote><p>quoted</p></blockquote>"
    assert_includes html, "&lt;b&gt;kept as text&lt;/b&gt;"
    assert_includes html, %(<img src="https://example.com/c.png" alt="chart")
    assert_includes html, "<div class=card>github.com</div>"
    assert_includes html, %(<h3 id="s2">Small</h3>)
    assert_equal [ "One" ], md.headings.map(&:text)
    assert_equal [ "github.com" ], ArticleMarkdown.domains_in("{{site GitHub.com}}\n{{ site x.io }}").first(1)
  end

  test "slugs are unique per language and drafts stay hidden" do
    a = Article.create!(locale: "zh", slug: "ai-tools", title: "AI", body: "x", published_at: 1.hour.ago)
    assert_not Article.new(locale: "zh", slug: "ai-tools", title: "Again", body: "x").valid?
    assert Article.new(locale: "en", slug: "ai-tools", title: "AI", body: "x").valid?
    assert_not Article.new(locale: "zh", slug: "Not A Slug!", title: "x", body: "x").valid?
    Article.create!(locale: "en", slug: "ai-tools", title: "AI", body: "x")                       # draft
    Article.create!(locale: "ja", slug: "ai-tools", title: "AI", body: "x", published_at: 1.day.from_now) # scheduled
    assert_equal [ "zh" ], a.published_locales
    assert_equal "scheduled", Article.find_by(locale: "ja").status
  end
end
