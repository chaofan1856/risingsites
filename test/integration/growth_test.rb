require "test_helper"

class GrowthTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def sign_in = post("/admin/api/session", params: { email: "admin", password: "admin" }, as: :json)

  test "badges: the original badge is unchanged; language, style and content can be chosen" do
    get "/badge/github.com"
    assert_equal "image/svg+xml", response.media_type
    assert_includes response.body, "visits/mo"
    assert_includes response.body, "#131a3a"
    get "/badge/github.com?lang=zh&style=light"
    assert_includes response.body, "全球 #"
    assert_includes response.body, "#ffffff"
    get "/badge/github.com?lang=en&show=category"
    assert_match(/#\d+ in /, response.body)
    get "/badge/github.com?lang=ja&show=growth"
    assert_match(/3か月で [+−]\d/, response.body)
    get "/badge/not-a-site.example?lang=es"
    assert_includes response.body, "sin ranking"
    get "/badges?d=github.com&lang=ko&style=light&show=growth"
    assert_includes response.body, "/badge/github.com?lang=ko&amp;show=growth&amp;style=light"
  end

  test "articles: published ones show, in their own language only" do
    Article.create!(locale: "zh", slug: "rising", title: "起飞的网站", summary: "摘要", body: "## 一\n正文\n\n{{site github.com}}", published_at: 1.hour.ago)
    Article.create!(locale: "zh", slug: "draft", title: "草稿", body: "x")
    get "/articles"
    assert_includes response.body, "起飞的网站"
    assert_not_includes response.body, "草稿"
    get "/articles/rising"
    assert_response :success
    assert_includes response.body, %(class="article-site card" href="/sites/github.com")
    assert_includes response.body, %(<link rel="alternate" hreflang="zh-CN" href="/articles/rising">)
    assert_not_includes response.body, %(rel="alternate" hreflang="en")
    get "/en/articles/rising"
    assert_redirected_to "/en/articles"
    get "/articles/draft"
    assert_response :not_found
    get "/"
    assert_includes response.body, "起飞的网站"
    get "/sitemaps/articles.xml"
    assert_includes response.body, "<loc>http://www.example.com/articles/rising</loc>"
  end

  test "admin: articles can be written, previewed and deleted" do
    sign_in
    post "/admin/api/articles/preview", params: { body: "{{site github.com}}\n{{site nope.example}}" }, as: :json
    assert_equal [ "nope.example" ], response.parsed_body["missing_sites"]
    post "/admin/api/articles", params: { article: { locale: "en", slug: "Bad Slug", title: "", body: "" } }, as: :json
    assert_response :unprocessable_content
    assert_match "请填写标题", response.parsed_body["error"]
    post "/admin/api/articles", params: { article: { locale: "en", slug: "first", title: "First", body: "Hello", published_at: 1.minute.ago.iso8601 } }, as: :json
    assert_response :created
    id = response.parsed_body["id"]
    get "/admin/api/articles"
    assert_equal "published", response.parsed_body.first["status"]
    delete "/admin/api/articles/#{id}"
    assert_response :no_content
  end

  test "admin: the social page previews posts and checks its settings" do
    sign_in
    get "/admin/api/social"
    assert_response :success
    body = response.parsed_body
    assert_not body.dig("telegram", "ready")
    assert_operator body["x_length"], :<=, 280
    patch "/admin/api/settings/social", params: { settings: { "social.telegram_chat" => "not a channel" } }, as: :json
    assert_response :unprocessable_content
    patch "/admin/api/settings/social", params: { settings: { "social.telegram_chat" => "@rs_channel", "social.locale" => "ja" } }, as: :json
    assert_response :success
    get "/admin/api/social"
    assert_equal "@rs_channel", response.parsed_body.dig("telegram", "chat")
    assert_equal "ja", response.parsed_body["locale"]
  end

  test "pages are gzipped for browsers that accept it" do
    get "/boards", headers: { "Accept-Encoding" => "gzip" }
    assert_equal "gzip", response.headers["Content-Encoding"]
  end

  test "parked and default server pages count as placeholders" do
    ["Domain Information", "Domain Parked", "IIS Windows Server", "Suspended Domain", "Default page",
     "vonetize.com is for sale"].each { |t| assert SiteClassifier.placeholder?(t, nil), t }
    ["Afternic", "GitHub", "Domain names, hosting and email", "Information about the domain name system"]
      .each { |t| assert_not SiteClassifier.placeholder?(t, nil), t }
  end

  test "category figures are worked out once and then read back" do
    real = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    CacheWarmer.run
    queries = 0
    counter = ->(*, payload) { queries += 1 unless payload[:name] == "SCHEMA" || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
      stats = CategoryStats.new("ai")
      [stats.count, stats.visits, stats.share, stats.median_growth, stats.growing_share, stats.new_count, stats.paying_count]
    end
    assert_operator queries, :<=, 1
  ensure
    Rails.cache = real
  end

  test "country boards are listed with the other boards" do
    get "/boards"
    assert_includes response.body, %(href="/countries/jp")
    assert_select "details.nav-menu a[href='/countries']"
    assert_select "header nav > a[href='/countries']", 0
    get "/en/boards"
    assert_includes response.body, "Rankings by country"
  end

  test "the footer and sign-up card link to the channels once they are set" do
    get "/monthly"
    assert_not_includes response.body, "https://x.com/"
    Setting.update_all_from({ "site.x" => "risingsites", "site.telegram" => "risingsites" })
    get "/monthly"
    assert_includes response.body, %(href="https://x.com/risingsites")
    assert_includes response.body, %(href="https://t.me/risingsites")
  end
end
