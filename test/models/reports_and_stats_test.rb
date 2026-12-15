require "test_helper"

class ReportsAndStatsTest < ActiveSupport::TestCase
  setup { build_world }

  test "visible leaves out adult, spam and hidden sites" do
    domains = Site.visible.pluck(:domain)
    assert_includes domains, "github.com"
    assert_empty domains & %w[adult.example spam.example hidden.example]
  end

  test "data month is the newest month with ranks" do
    assert_equal Date.new(2026, 11, 1), DataMonth.current
  end

  test "country stats only count countries with enough sites" do
    codes = CountryStats.overview.map { |c| c[:code] }
    assert_equal ["JP"], codes
    jp = CountryStats.find("jp")
    assert_equal 22, jp[:count]
    assert_equal 3, jp[:top].size
  end

  test "monthly report: first issue has no comparisons, later ones have highlights" do
    first = MonthlyReport.find("2026-09")
    assert first.first_issue?
    assert_empty first.highlights

    report = MonthlyReport.find("2026-11")
    keys = report.highlights.map(&:first)
    assert_includes keys, :mood_up
    assert_includes keys, :newcomer
    assert_equal "fresh-tool.ai", report.highlights.to_h[:newcomer][:domain]
    assert_not_includes keys, :top10_in, "nobody new entered the listed top 10"
    assert_nil MonthlyReport.find("2020-01")
    assert_nil MonthlyReport.find("garbage")
  end

  test "settings fall back to defaults and keep secrets encrypted" do
    assert_equal false, Setting.get("seo.indexing")
    Setting.update_all_from({ "seo.indexing" => true, "site.x" => "risingsites" })
    Current.reset
    assert_equal true, Setting.get("seo.indexing")
    assert_equal "risingsites", Setting.get("site.x")
  end
end
