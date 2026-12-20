require "test_helper"

# Every public page opens in every language, and what must never show stays out of the lists.
class PublicPagesTest < ActionDispatch::IntegrationTest
  setup { build_world }

  PATHS = %w[
    / /boards /trending /new /top /monetized /categories /categories/dev
    /countries /countries/jp /countries/jp?category=dev /countries/jp?sort=growth /countries/jp?sort=newest
    /monthly /monthly/2026-11 /monthly/2026-10 /monthly/2026-09
    /compare /compare?d=github.com,jp1.example.jp /tld-check /sites/github.com /sites/jp2.example.jp
    /following /following?d=github.com,missing.example /search?q=github
    /methodology /faq /about /advertise /badges /contact /privacy /terms /subscribe
  ].freeze

  test "every page opens in all six languages" do
    %w[zh en ja ko ru es].each do |locale|
      PATHS.each do |path|
        url = locale == "zh" ? path : "/#{locale}#{path == "/" ? "" : path}"
        get url
        assert_response :success, "#{url} returned #{response.status}"
      end
    end
  end

  test "public pages set no cookies" do
    %w[/ /top /sites/github.com /countries/jp].each do |path|
      get path
      assert_nil response.headers["Set-Cookie"], "#{path} set a cookie"
    end
  end

  test "adult, spam and hidden sites stay out of boards and search" do
    %w[/top /trending /categories/other /search?q=example /countries/jp].each do |path|
      get path
      %w[adult.example spam.example hidden.example].each do |domain|
        assert_not_includes response.body, domain, "#{domain} showed on #{path}"
      end
    end
  end

  test "an adult site's own page is a 404" do
    get "/sites/adult.example"
    assert_response :not_found
  end

  test "country codes are normalised and unknown countries go back to the list" do
    get "/countries/JP"
    assert_redirected_to "/countries/jp"
    get "/countries/zz"
    assert_redirected_to "/countries"
  end

  test "a country board needs enough sites" do
    get "/countries"
    assert_includes response.body, "/countries/jp"
    assert_not_includes response.body, "/countries/us" # only two US sites in this world
  end

  test "search shows the matching board and highlights each word" do
    get "/search?q=#{CGI.escape("日本")}"
    assert_includes response.body, %(href="/countries/jp")
    get "/search?q=JP+description"
    assert_response :success
    assert_includes response.body, "<mark>JP</mark>"
  end

  test "every page has a skip link, icons and a share image for its language" do
    get "/ja/top"
    assert_includes response.body, %(class="skip-link" href="#main")
    assert_includes response.body, %(id="main")
    assert_includes response.body, %(<link rel="manifest" href="/manifest.webmanifest">)
    assert_includes response.body, %(<meta property="og:image" content="http://www.example.com/og/share-ja.jpg">)
    Setting.update_all_from({ "seo.og_image" => "https://cdn.example/custom.png" })
    get "/ja/top"
    assert_includes response.body, %(content="https://cdn.example/custom.png")
    %w[zh en ja ko ru es].each { |l| assert File.exist?(Rails.root.join("public/og/share-#{l}.jpg")), l }
  end

  test "unknown pages are a friendly 404" do
    get "/nope-this-page"
    assert_response :not_found
    get "/monthly/2020-01"
    assert_response :not_found
  end

  test "short domain addresses redirect to the site page" do
    get "/github.com"
    assert_redirected_to "/sites/github.com"
    get "/en/github.com"
    assert_redirected_to "/en/sites/github.com"
  end

  test "pages are noindex while indexing is off and open once it is on" do
    get "/top"
    assert_includes response.body, %(<meta name="robots" content="noindex">)
    assert_not_includes response.body, "application/ld+json"

    Setting.update_all_from({ "seo.indexing" => true })
    get "/top"
    assert_not_includes response.body, %(<meta name="robots" content="noindex">)
    assert_includes response.body, "application/ld+json"
    get "/following"
    assert_includes response.body, %(<meta name="robots" content="noindex">), "following stays out of search"
  end

  test "robots.txt follows the indexing switch" do
    get "/robots.txt"
    assert_includes response.body, "Disallow: /\n"
    Setting.update_all_from({ "seo.indexing" => true })
    get "/robots.txt"
    everyone = response.body.split("User-agent: *\n").last
    assert_includes everyone, "Disallow: /admin"
    assert_not_includes everyone, "Disallow: /\n", "open to search engines"
    assert_includes response.body, "User-agent: GPTBot\nDisallow: /", "AI training crawlers stay out"
  end

  test "sitemaps list pages, countries and sites in every language" do
    get "/sitemap.xml"
    assert_response :success
    get "/sitemaps/pages.xml"
    assert_includes response.body, "/countries/jp"
    assert_includes response.body, "/ja/monthly/2026-11"
    get "/sitemaps/sites-1.xml"
    assert_includes response.body, "/sites/github.com"
    assert_not_includes response.body, "adult.example"
  end

  test "analytics code loads only with a measurement id, and only after consent" do
    get "/"
    assert_not_includes response.body, "googletagmanager"
    Setting.update_all_from({ "analytics.ga_measurement_id" => "G-TEST123" })
    get "/"
    assert_includes response.body, "G-TEST123"
    assert_not_includes response.body, %(<script async src="https://www.googletagmanager.com), "no Google script in the page before consent"
  end
end
