require "test_helper"

# Categories, which sites may go on the boards, the monthly article drafts and the
# estimate confidence note.
class QualityTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def sign_in = post("/admin/api/session", params: { email: "admin", password: "admin" }, as: :json)

  test "classifier: business sites, other languages and domain words" do
    c = ->(domain, text) { SiteClassifier.category(domain, text) }
    assert_equal "business", c.("acme.com", "Semiconductor company and electronics manufacturer")
    assert_equal "business", c.("jobs.example", "Find jobs and careers near you")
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
