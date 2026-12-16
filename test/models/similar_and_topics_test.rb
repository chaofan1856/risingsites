require "test_helper"

# Finer categories (subcategory) and "sites like X".
class SimilarAndTopicsTest < ActionDispatch::IntegrationTest
  test "new categories and finer topics come from what a homepage says" do
    assert_equal "food", SiteClassifier.category("tastyhome.example", "Easy dinner recipes and cooking tips")
    assert_equal "recipes", SiteClassifier.subcategory("food", "Easy dinner recipes and cooking tips")
    assert_equal "auto", SiteClassifier.category("cars.example", "Buy and sell used cars near you")
    assert_equal "marketplace", SiteClassifier.subcategory("auto", "Buy and sell used cars near you")
    assert_equal "jobs", SiteClassifier.category("work.example", "Latest jobs and vacancies, apply today")
    assert_equal "realestate", SiteClassifier.category("homes.example", "Real estate for sale & for rent in Belgium")
    assert_equal "books", SiteClassifier.category("read.example", "Read web novels and fiction online free")
    assert_equal "news", SiteClassifier.subcategory("media", "Senaste nyheterna och nyheter från Sverige")
    assert_equal "crypto", SiteClassifier.subcategory("finance", "Buy bitcoin and crypto with low fees")
    lvbp = "Sigue toda la acción de la Liga Venezolana de Béisbol Profesional. Resultados, estadísticas en vivo y noticias"
    assert_equal "media", SiteClassifier.category("lvbp.example", lvbp)
    assert_equal "sports", SiteClassifier.subcategory("media", lvbp)
    assert_nil SiteClassifier.subcategory("other", "anything")
    assert_nil SiteClassifier.subcategory("media", "nothing that fits")
    # Parked-domain and unfinished-template pages are not sites.
    assert SiteClassifier.placeholder?("x.example", "x.example has been informing visitors about topics such as free movies.")
    assert SiteClassifier.placeholder?("Pest Control", "Static city and sub-service pages generated from cities.json and templates.")
    # "Book an appointment" is not a book site.
    assert_not_equal "books", SiteClassifier.category("salon.example", "Book an appointment at salons and spas near you")
  end

  test "a category change by hand refreshes the finer topic" do
    site = make_site("dl.example", name: "Downloader", category: "media", base_rank: 5_000)
    site.update!(description: "Watch movies and TV series online")
    assert_equal "video", site.subcategory
    site.update!(category: "other")
    assert_nil site.subcategory
  end

  test "similar sites: shared words first, then topic; same brand and hidden sites left out" do
    me = make_site("tikdl.example", name: "TikDL", category: "media", base_rank: 5_000, description: "TikTok video downloader without watermark", subcategory: "video")
    a = make_site("savetok.example", name: "SaveTok", category: "media", base_rank: 9_000, description: "Download TikTok videos without watermark in HD")
    b = make_site("moviebox.example", name: "MovieBox", category: "media", base_rank: 6_000, description: "Watch movies online", subcategory: "video")
    c = make_site("gardening.example", name: "Garden", category: "ecommerce", base_rank: 5_000, description: "Seeds and garden tools")
    make_site("tikdl.example.org", name: "TikDL mirror", category: "media", base_rank: 7_000, description: "TikTok video downloader without watermark")
    make_site("hidden-tok.example", name: "Hidden", category: "media", base_rank: 8_000, description: "TikTok downloader watermark", hidden: true)
    me.update_columns(subcategory: "video"); b.update_columns(subcategory: "video")

    found = SimilarSites.new(me).call(10).map(&:domain)
    assert_equal "savetok.example", found.first, "shares the most distinctive words"
    assert_includes found, "moviebox.example"
    assert_not_includes found, c.domain
    assert_not_includes found, "tikdl.example.org", "same brand"
    assert_not_includes found, "hidden-tok.example"
    assert_operator found.index("savetok.example"), :<, found.index("moviebox.example")

    get "/sites/tikdl.example/similar"
    assert_response :success
    assert_select "h1", "和 tikdl.example 相似的网站"
    assert_select ".similar-list li", found.size
    assert_select "a[href='/compare?d=tikdl.example%2Csavetok.example']"
    get "/en/sites/tikdl.example"
    assert_select "#similar a[href='/en/sites/tikdl.example/similar']"
    assert_select ".chips .chip", text: "Media · Video & TV"
  end

  test "a site saying too little gets no made-up neighbours" do
    lone = make_site("lone.example", name: "Zqxvwy", category: "other", base_rank: 5_000, description: "Plkmnb")
    assert_empty SimilarSites.new(lone).call.to_a
    get "/sites/lone.example/similar"
    assert_response :success
    assert_select "meta[name=robots][content*=noindex]"
  end

  test "category page filters by finer topic" do
    make_site("newsy.example", name: "Newsy", category: "media", base_rank: 5_000, description: "Breaking news every hour")
    make_site("tunes.example", name: "Tunes", category: "media", base_rank: 6_000, description: "Music and radio online")
    Site.find_each { |s| s.update_columns(subcategory: SiteClassifier.subcategory(s.category, "#{s.name} #{s.description}")) }
    get "/categories/media"
    assert_select ".sub-chips a", text: /新闻/
    get "/categories/media", params: { sub: "news" }
    assert_includes response.body, "newsy.example"
    assert_select "#all-sites a[href='/sites/tunes.example']", 0
    get "/categories/food"
    assert_response :success
  end

  test "broad words only keep a site out of other" do
    assert_equal "dev", SiteClassifier.category("debian.example", "Debian Linux operating system distribution")
    assert_equal "business", SiteClassifier.category("parcel.example", "Send parcels across Europe")
    # "Software" alone does not pull a time tracker out of productivity.
    assert_equal "productivity", SiteClassifier.category("tt.example", "Automatic time tracking software with a timer")
    assert_equal "travel", SiteClassifier.category("ship.example", "Book cruises to the Caribbean")
    assert_equal "gov", SiteClassifier.category("city.example", "Portal del Ayuntamiento de Sevilla")
    assert_equal "logistics", SiteClassifier.subcategory("business", "Package delivery and tracking")
  end

  test "technical parking pages count as placeholders" do
    assert SiteClassifier.placeholder?("Domain Information", nil)
    assert SiteClassifier.placeholder?("Remoby", "This domain is an active and legitimate web address operated by Remoby LTD for technical purposes.")
    assert_not SiteClassifier.placeholder?("Domain information for .uk", "Look up who owns a .uk domain")
  end

  test "thai and indonesian betting sites count as gambling" do
    assert SiteClassifier.gambling?("m98.example", "M98 เว็บตรงไม่ผ่านเอเย่นต์ ฝากถอนภายใน 10 วินาที")
    assert SiteClassifier.gambling?("w4d.example", "Rasakan sensasi hiburan digital bersama WASIAT4D")
    # Coin Master tips mention free spins but are not gambling.
    assert_not SiteClassifier.gambling?("tips.example", "Today's Coin Master free spins and coin links")
  end
end
