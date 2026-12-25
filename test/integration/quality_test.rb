require "test_helper"

# Categories, which sites may go on the boards, the monthly article drafts and the
# estimate confidence note.
class QualityTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def sign_in = post("/admin/api/session", params: { email: "admin", password: "admin" }, as: :json)

  test "classifier: business sites, other languages and domain words" do
    c = ->(domain, text) { SiteClassifier.category(domain, text) }
    assert_equal "business", c.("acme.com", "Semiconductor company and electronics manufacturer")
    assert_equal "jobs", c.("jobs.example", "Find jobs and careers near you")
    assert_equal "media", c.("gazete.example", "Haberler, son dakika haberleri")
    assert_equal "ecommerce", c.("laden.example", "Mode günstig kaufen, versandkostenfrei")
    assert_equal "media", c.("meteo.example", "Previsioni del tempo per le città")
    # AI platforms that talk about "enterprise" stay AI.
    assert_equal "ai", c.("glean.example", "The Enterprise AI platform for your enterprise, with AI agents")
    # Domain words only when the text says nothing; "display" is not a game.
    assert_equal "ecommerce", c.("bestshop.example", "")
    assert_equal "other", c.("lcds-display.example", "")
    # Word fragments don't count: information is not education, comprehensive is not shopping.
    assert_equal "other", c.("x.example", "IP Information")
    assert_equal "other", c.("y.example", "A comprehensive overview")
  end

  test "boards: sites with nothing to show wait for review, approval lets them in" do
    junk = make_site("rocket.example", name: "Redirecting...", category: "other", base_rank: 20_000, growth: 3.0)
    bare = make_site("bare.example", name: "H2h", category: "other", base_rank: 21_000, growth: 3.0)
    bare.update_columns(description: nil)
    blank = make_site("blank.example", name: " ", category: "dev", base_rank: 22_000, growth: 3.0)
    blank.update_columns(description: nil)
    [junk, bare, blank].each do |s|
      assert_not s.reload.board_ready?, s.domain
      assert_not Site.trending.exists?(s.id), s.domain
      assert Site.needs_review.exists?(s.id), s.domain
    end
    assert Site.trending.exists?(@jp.last.id)
    get "/trending"
    assert_not_includes response.body, "rocket.example"

    sign_in
    get "/admin/api/sites", params: { filter: "review" }, as: :json
    assert_equal %w[bare.example blank.example rocket.example], response.parsed_body["items"].map { _1["domain"] }.sort
    assert_equal false, response.parsed_body["items"].first["board_ready"]
    patch "/admin/api/sites/#{bare.id}", params: { site: { board_approved: true }, locked: true }, as: :json
    assert_response :success
    assert Site.trending.exists?(bare.id)
    assert_not Site.needs_review.exists?(bare.id)
    get "/admin/api/dashboard", as: :json
    assert_equal 2, response.parsed_body["review"]
  end

  test "board check agrees in Ruby and SQL" do
    make_site("a.example", name: "Home", category: "dev", base_rank: 30_000)
    make_site("b.example", name: "b.example", category: "dev", base_rank: 31_000).update_columns(description: nil)
    make_site("c.example", name: "Cool", category: "dev", base_rank: 32_000).update_columns(description: nil)
    Site.visible.each { |s| assert_equal Site.board_ready.exists?(s.id), s.board_ready?, s.domain }
  end

  test "monthly article: a draft in every language, made once, with live site cards" do
    make_site("riser.example", name: "Riser", category: "ai", base_rank: 40_000, growth: 2.0)
    made = MonthlyArticleDraft.new.create!
    assert_equal Setting::LOCALES.sort, made.sort
    slug = MonthlyArticleDraft.slug(DataMonth.current)
    drafts = Article.where(slug: slug)
    assert_equal 6, drafts.count
    assert drafts.all? { _1.published_at.nil? }
    zh = drafts.find_by(locale: "zh")
    assert_includes zh.title, "2026 年 11 月"
    assert_includes zh.body, "## 涨得最快的网站"
    assert_includes zh.body, "{{site riser.example}}"
    assert_includes drafts.find_by(locale: "en").body, "](/en/monthly/2026-11)"
    assert_includes drafts.find_by(locale: "ru").title, "за ноябрь 2026 года"
    assert_empty MonthlyArticleDraft.new.create!

    zh.destroy
    sign_in
    post "/admin/api/articles/monthly_draft", as: :json
    assert_equal ["zh"], response.parsed_body["created"]
    get "/articles/#{slug}"
    assert_response :not_found # still a draft
  end

  test "site page: estimate confidence by rank and history" do
    assert_equal :high, @github.estimate_confidence[:level]
    assert_equal :medium, make_site("mid.example", name: "Mid", category: "dev", base_rank: 50_000).estimate_confidence[:level]
    assert_equal :low, make_site("far.example", name: "Far", category: "dev", base_rank: 400_000).estimate_confidence[:level]
    # Only one month of data: one level lower.
    assert_equal :medium, @fresh.estimate_confidence[:level]
    c = @github.estimate_confidence
    assert_operator c[:low], :<, @github.latest_visits
    assert_operator c[:high], :>, @github.latest_visits
    get "/sites/github.com"
    assert_select "details.confidence.conf-high"
    assert_includes response.body, "估算可信度"
    get "/en/sites/fresh-tool.ai"
    assert_includes response.body, "Estimate confidence"
    assert_includes response.body, "1 month(s) of data"
  end

  test "business category has a page in every language" do
    Setting::LOCALES.each do |l|
      get(l == "zh" ? "/categories/business" : "/#{l}/categories/business")
      assert_response :success, l
    end
  end
end

class MoreQualityTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def sign_in = post("/admin/api/session", params: { email: "admin", password: "admin" }, as: :json)

  def crawl_html(domain, html)
    c = HomepageCrawl.new(domain)
    c.define_singleton_method(:robots_blocks_home?) { false }
    c.define_singleton_method(:fetch) { |*| { host: domain, html: true, body: html } }
    c.call
  end

  test "crawler: descriptions from twitter tags, JSON-LD, or a sentence naming the site" do
    r = crawl_html("tw.example", %(<html><head><title>Tw</title><meta name="twitter:description" content="A tool for writing notes quickly."></head></html>))
    assert_equal "A tool for writing notes quickly.", r.description
    r = crawl_html("ld.example", %(<html><head><title>LD</title><script type="application/ld+json">{"@type":"WebSite","description":"Britain\\u2019s railway, run and looked after."}</script></head></html>))
    assert_equal "Britain’s railway, run and looked after.", r.description
    r = crawl_html("acme.example", %(<html><head><title>Acme</title></head><body><nav><p>Home. Blog. About.</p></nav><p>We use cookies to improve this site, see our policy.</p><p>Acme makes sturdy garden tools for small farms and gardens.</p></body></html>))
    assert_equal "Acme makes sturdy garden tools for small farms and gardens.", r.description
    # A paragraph that doesn't name the site (a news teaser) is not a description.
    r = crawl_html("news.example", %(<html><head><title>Daily Paper</title></head><body><p>The new government has a critical opportunity to change course this year.</p></body></html>))
    assert_nil r.description
  end

  test "crawler: a page that only forwards is followed" do
    c = HomepageCrawl.new("fwd.example")
    assert_equal "/de/", c.send(:soft_redirect, %(<meta http-equiv="refresh" content="0; url=/de/">))
    assert_equal "https://fwd.example/home", c.send(:soft_redirect, %(<script>window.location.href = "https://fwd.example/home"</script>))
  end

  test "a better crawl replaces a placeholder name, never a checked one" do
    s = make_site("ph.example", name: "Redirecting...", category: "dev", base_rank: 50_000)
    s.apply_crawl!(HomepageCrawl::Result.new(status: :ok, listed: true, name: "Photo Hub", providers: []))
    assert_equal "Photo Hub", s.reload.name
    s.update_columns(name: "Home", reviewed_at: Time.current)
    s.apply_crawl!(HomepageCrawl::Result.new(status: :ok, listed: true, name: "Other", providers: []))
    assert_equal "Home", s.reload.name
  end

  test "review list: reasons, same-name batches and bulk actions" do
    a = make_site("clone1.example", name: "H2h", category: "other", base_rank: 20_000, growth: 3.0)
    b = make_site("clone2.example", name: "H2h", category: "other", base_rank: 20_500, growth: 3.0)
    c = make_site("lone.example", name: "Loading...", category: "dev", base_rank: 21_000, growth: 3.0)
    [a, b].each { _1.update_columns(description: nil) }
    sign_in
    get "/admin/api/sites", params: { filter: "review", why: "same_name" }, as: :json
    assert_equal %w[clone1.example clone2.example], response.parsed_body["items"].map { _1["domain"] }
    get "/admin/api/sites", params: { filter: "review", why: "junk_name" }, as: :json
    assert_equal %w[lone.example], response.parsed_body["items"].map { _1["domain"] }
    post "/admin/api/sites/batch", params: { ids: [a.id, b.id], do: "hide" }, as: :json
    assert_equal 2, response.parsed_body["updated"]
    assert a.reload.hidden && b.reload.hidden
    post "/admin/api/sites/batch", params: { ids: [c.id], do: "approve" }, as: :json
    assert Site.trending.exists?(c.id)
    post "/admin/api/sites/batch", params: { ids: [c.id], do: "delete" }, as: :json
    assert_response :unprocessable_content
  end

  test "covers still to draw: missing ones and those with an older title" do
    Dir.mktmpdir do |dir|
      ENV["COVERS_DIR"] = dir
      new = ->(slug, **more) { Article.create!(locale: "zh", slug: slug, title: slug, body: "x", published_at: 1.hour.ago, **more) }
      art = new.("mine")
      new.("draft", published_at: nil)
      new.("elsewhere", cover_url: "https://a.com/x.jpg")
      new.("before", cover_url: "/covers/before-zh-0123abcd.jpg")
      get "/admin/api/articles/covers_due"
      assert_response :unauthorized
      post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
      due = -> { get "/admin/api/articles/covers_due"; response.parsed_body }
      assert_equal [ [ art.id ], DataMonth.current.strftime("%Y-%m") ], due.().values_at("articles", "report")
      jpeg = Base64.strict_encode64("\xFF\xD8\xFF\xE0picture".b)
      post "/admin/api/articles/#{art.id}/cover", params: { image: jpeg }, as: :json
      I18n.available_locales.each { |l| post "/admin/api/reports/latest/cover", params: { locale: l, image: jpeg }, as: :json }
      assert_equal [ [], nil ], due.().values_at("articles", "report")
      art.reload.update!(summary: "new summary")
      assert_equal [], due.()["articles"], "the picture doesn't show the summary"
      art.update!(title: "Another title")
      assert_equal [ art.id ], due.()["articles"]
    ensure
      ENV.delete("COVERS_DIR")
    end
  end

  test "article covers: drawn in the console, uploaded as JPEG, served and replaced" do
    Dir.mktmpdir do |dir|
      ENV["COVERS_DIR"] = dir
      art = Article.create!(locale: "zh", slug: "covered", title: "封面测试", body: "{{site github.com}}", published_at: 1.hour.ago)
      sign_in
      get "/admin/api/articles/#{art.id}/cover", as: :json
      assert_equal "封面测试", response.parsed_body["title"]
      assert_equal "github.com", response.parsed_body["sites"].first["domain"]
      jpeg = "\xFF\xD8\xFF\xE0fakejpeg".b
      post "/admin/api/articles/#{art.id}/cover", params: { image: "data:image/jpeg;base64,#{Base64.strict_encode64(jpeg)}" }, as: :json
      url = art.reload.cover_url
      assert_match %r{\A/covers/covered-zh-a[0-9a-f]{12}\.jpg\z}, url
      get url
      assert_equal "image/jpeg", response.media_type
      assert_equal jpeg, response.body.b
      post "/admin/api/articles/#{art.id}/cover", params: { image: Base64.strict_encode64("<svg/>") }, as: :json
      assert_response :unprocessable_content
      post "/admin/api/articles/#{art.id}/cover", params: { image: Base64.strict_encode64(jpeg) }, as: :json
      assert_not File.exist?(File.join(dir, File.basename(url))), "old cover removed"
      get "/articles/covered"
      assert_includes response.body, %(property="og:image" content="http://www.example.com#{art.reload.cover_url}")
    ensure
      ENV.delete("COVERS_DIR")
    end
  end

  test "site page: change against a year ago once there are 13 months" do
    months = (0..12).map { |i| Date.new(2025, 11, 1) >> i }
    s = make_site("year.example", name: "Year", category: "dev", base_rank: 8_000, growth: 1.05, months: months)
    assert s.change_over(12)
    get "/sites/year.example"
    assert_includes response.body, "比一年前"
    get "/sites/github.com"
    assert_not_includes response.body, "比一年前" # only 3 months in the test world
  end
end

class YearlyAndSharingTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def sign_in = post("/admin/api/session", params: { email: "admin", password: "admin" }, as: :json)

  test "yearly board ranks by change against a year ago, in every menu and on site pages" do
    a = make_site("yearup.example", name: "Year Up", category: "dev", base_rank: 40_000, growth: 1.2)
    b = make_site("yearflat.example", name: "Year Flat", category: "dev", base_rank: 30_000, growth: 1.0)
    a.update_columns(growth_12m: 4.0)
    b.update_columns(growth_12m: 0.1)
    assert_equal [a.id, b.id], Site.yearly.where(id: [a.id, b.id]).pluck(:id)
    get "/yearly"
    assert_response :success
    assert_includes response.body, "年度榜"
    assert_includes response.body, "12 个月变化"
    assert_operator response.body.index("yearup.example"), :<, response.body.index("yearflat.example")
    get "/en/yearly"
    assert_includes response.body, "Yearly risers"
    get "/boards"
    assert_includes response.body, %(href="/yearly")
    assert_equal 1, a.board_positions[:yearly]
    assert_nil @github.board_positions[:yearly]
    get "/sites/yearup.example"
    assert_includes response.body, "年度榜"
  end

  test "sites without a description get their category and rank instead" do
    s = make_site("nodesc.example", name: "No Desc", category: "games", base_rank: 12_345)
    s.update_columns(description: " ")
    get "/sites/nodesc.example"
    assert_includes response.body, %(<p class="lead">游戏类网站 · 全球第 #{ActiveSupport::NumberHelper.number_to_delimited(s.reload.latest_rank)} 名</p>)
    s.update_columns(category: "other")
    get "/en/sites/nodesc.example"
    assert_includes response.body, "Ranked #"
  end

  test "parked and default server pages count as placeholders" do
    assert SiteClassifier.placeholder?("Domain Default page", nil)
    assert SiteClassifier.placeholder?("Welcome to CentOS", nil)
    assert_not SiteClassifier.placeholder?("CentOS Forums", nil)
  end

  test "monthly report share pictures: drawn per language, used as og:image" do
    Dir.mktmpdir do |dir|
      ENV["COVERS_DIR"] = dir
      month = DataMonth.current.strftime("%Y-%m")
      sign_in
      get "/admin/api/reports/latest/cover", as: :json
      assert_equal month, response.parsed_body["month"]
      zh = response.parsed_body["locales"].find { _1["locale"] == "zh" }
      assert_includes zh["title"], "网站流量月报"
      assert_includes zh["subtitle"], "第"
      assert_equal 6, response.parsed_body["locales"].size
      jpeg = Base64.strict_encode64("\xFF\xD8\xFF\xE0report".b)
      post "/admin/api/reports/latest/cover", params: { locale: "ja", image: jpeg }, as: :json
      assert_match %r{\A/covers/report-#{month}-ja\.jpg\?v=\d+\z}, response.parsed_body["url"]
      post "/admin/api/reports/latest/cover", params: { locale: "xx", image: jpeg }, as: :json
      assert_response :unprocessable_content
      get "/ja/monthly/#{month}"
      assert_match %r{property="og:image" content="http://www.example.com/covers/report-#{month}-ja\.jpg\?v=\d+"}, response.body
      get "/monthly/#{month}"
      assert_includes response.body, "/og/share-zh.jpg" # not drawn yet: the site-wide picture
      get "/covers/report-#{month}-ja.jpg"
      assert_equal "image/jpeg", response.media_type
    ensure
      ENV.delete("COVERS_DIR")
    end
  end
end
