require "test_helper"

class SearchAndClassifyTest < ActiveSupport::TestCase
  setup do
    build_world
    @editor = make_site("cutpro.example", name: "CutPro", category: "design", base_rank: 7_000, country: "DE")
    @editor.update_columns(description: "An online editor for video, right in the browser")
  end

  test "words are matched separately, in any order" do
    assert_includes SiteSearch.new("video editor").base.pluck(:domain), "cutpro.example"
    assert_empty SiteSearch.new("video spreadsheet").base
  end

  test "words in the domain or name rank above words only in the description" do
    tool = make_site("videoeditor.example", name: "Video Editor", category: "design", base_rank: 90_000)
    assert_equal [tool.domain, @editor.domain], SiteSearch.new("video editor").scope.pluck(:domain)
  end

  test "category and country names in any language point to their boards" do
    assert_includes SiteSearch.new("日本").topics, [:country, "JP"]
    assert_includes SiteSearch.new("japan").topics, [:country, "JP"]
    assert_includes SiteSearch.new("AI 工具").topics, [:category, "ai"]
    assert_includes SiteSearch.new("juegos").topics, [:category, "games"]
    assert_empty SiteSearch.new("x").topics
    assert_not_includes SiteSearch.new("deutschland").topics, [:country, "DE"], "Germany has no board here (too few sites)"
  end

  test "adult wording in a description is caught, without catching the news" do
    assert HomepageCrawl.adult_text?("Xahani", "xahani.com", "Indian sex stories in Hindi")
    assert HomepageCrawl.adult_text?("Best and FREE adult videos", "cutetube.online", nil)
    assert HomepageCrawl.adult_text?("無料", "x.jp", "無料エロ動画まとめ")
    assert_not HomepageCrawl.adult_text?("Daily News", "news.example", "Leaked documents show the plan")
    assert_not HomepageCrawl.adult_text?("Vuukle", "vuukle.com", "widgets, all from a single Jav...")
    assert_not HomepageCrawl.adult_text?("Escort carrier history", "navy.example", "Ships of the fleet")
  end
end
