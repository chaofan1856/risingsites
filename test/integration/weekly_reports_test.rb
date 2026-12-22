require "test_helper"

class WeeklyReportsTest < ActionDispatch::IntegrationTest
  setup do
    build_world
    WeeklyReport.create!(week: "2026-12-14", prev_week: "2026-12-07", data: data)
    WeeklyReport.create!(week: "2026-12-21", prev_week: "2026-12-14", data: data)
  end

  def data
    { stats: { sites: 1000, newcomers: 5, up: 400, down: 300 }, risers: [ [ @jp[0].id, 3000, 900_000, 6000, 500_000 ] ], entered: [],
      fallers: [ [ @jp[1].id, 6000, 500_000, 3000, 900_000 ] ], categories: [ { key: "dev", count: 12, growth: 0.031 }, { key: "ai", count: 11, growth: -0.02 } ] }
  end

  test "weekly pages open in every language, and unknown weeks are a 404" do
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      %w[/weekly /weekly/2026-12-14 /weekly/2026-12-21].each do |path|
        get "#{prefix}#{path}"
        assert_response :success, "#{prefix}#{path}"
        assert_no_match(/translation missing|translation_missing/i, response.body)
        assert_includes response.body, "jp1.example.jp"
      end
    end
    get "/weekly/2026-12-20"
    assert_response :not_found
    get "/weekly/2026-99-99"
    assert_response :not_found
    get "/sitemaps/pages.xml"
    assert_includes response.body, "/weekly/2026-12-21"
  end

  test "the weekly list also opens before the first issue" do
    WeeklyReport.delete_all
    get "/en/weekly"
    assert_response :success
  end

  test "the console shows the updates, saves the switches and starts a run" do
    get "/admin/api/updates"
    assert_response :unauthorized
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    get "/admin/api/updates"
    assert_response :success
    assert_equal "2026-12-21", response.parsed_body.dig("weekly", "latest")

    patch "/admin/api/settings/updates", params: { settings: { "updates.weekly_day" => "9" } }, as: :json
    assert_response :unprocessable_content
    patch "/admin/api/settings/updates", params: { settings: { "updates.weekly_day" => "5", "updates.weekly_on" => false } }, as: :json
    assert_response :success
    assert_equal false, response.parsed_body["updates.weekly_on"]

    Dir.mktmpdir do |dir|
      ENV["SCHEDULER_STATE"] = dir
      post "/admin/api/updates/run", params: { kind: "weekly" }, as: :json
      assert_response :success
      assert_path_exists "#{dir}/update.requested"
      post "/admin/api/updates/run", params: { kind: "weekly" }, as: :json
      assert_response :unprocessable_content
      assert_equal "weekly", AutoUpdate.claim # also while the weekly switch is off
    ensure
      ENV.delete("SCHEDULER_STATE")
    end
  end
end
