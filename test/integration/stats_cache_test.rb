require "test_helper"

class StatsCacheTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    build_world
    @old_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
  end

  teardown { Rails.cache = @old_cache }

  # Replaces a module's method while the block runs.
  def swap(mod, name, body)
    original = mod.method(name)
    mod.define_singleton_method(name, &body)
    yield
  ensure
    mod.define_singleton_method(name, original)
  end

  def edit(attrs) = patch("/admin/api/sites/#{@github.id}", params: { site: attrs }, as: :json)

  test "saving keeps bans, counters and figures" do
    Rails.cache.write([ "ban", "203.0.113.9" ], true)
    Site.ranked_count
    edit({ hidden: true })
    assert_response :success
    assert Rails.cache.read([ "ban", "203.0.113.9" ])
    assert Rails.cache.exist?([ "ranked-count", DataMonth.current ])
  end

  test "only edits that change the figures ask for new ones" do
    assert_no_enqueued_jobs(only: WarmCacheJob) { edit({ description: "A new description" }) }
    assert_enqueued_with(job: WarmCacheJob) { edit({ hidden: true }) }
  end

  test "a new description shows at once" do
    get "/top"
    get "/top"
    assert_equal "hit", response.headers["X-Page-Cache"]
    edit({ description: "Freshly written words" })
    get "/top"
    assert_equal "miss", response.headers["X-Page-Cache"]
    assert_includes response.body, "Freshly written words"
  end

  test "a refresh switches to new figures and drops older versions" do
    before = Site.category_counts["dev"]
    edit({ hidden: true })
    Current.reset
    assert_equal before, Site.category_counts["dev"], "old figures answer until the refresh"
    first = StatsCache.refresh!
    assert_equal before.to_i - 1, Site.category_counts["dev"].to_i
    Current.reset
    assert_equal first, StatsCache.version
    key = [ "stats", first, "category-counts", DataMonth.current ]
    assert Rails.cache.exist?(key)
    StatsCache.refresh!
    assert Rails.cache.exist?(key), "pages being built may still use the last version"
    StatsCache.refresh!
    assert_not Rails.cache.exist?(key)
  end

  test "past reports are kept through edits, and a hidden site still disappears from them" do
    old = make_site("old.example", name: "Old", category: "dev", base_rank: 4_000, months: [ Date.new(2026, 5, 1), Date.new(2026, 6, 1) ], growth: 2.0)
    old.update_columns(latest_rank: 2_000)
    DataMonth.reset!
    StatsCache.refresh!
    report = -> { MonthlyReport.new(Date.new(2026, 6, 1)).risers.map { |e| e.site.domain } }
    assert_equal %w[old.example], report.call
    assert Rails.cache.exist?([ "monthly-archive", DataMonth.current, Date.new(2026, 6, 1), :risers, 10 ])
    old.update!(hidden: true)
    assert_empty report.call
  end

  test "a failed refresh leaves the site on the old figures" do
    version = StatsCache.refresh!
    swap(CacheWarmer, :run, ->(**) { raise "boom" }) { assert_raises(RuntimeError) { StatsCache.refresh! } }
    Current.reset
    assert_equal version, StatsCache.version
  end

  test "the refresh request is removed, unless another edit came in meanwhile" do
    Dir.mktmpdir do |dir|
      file = Pathname(dir).join("requested")
      swap(StatsCache, :flag, -> { file }) do
        FileUtils.touch(file, mtime: 1.minute.ago.to_time)
        StatsCache.refresh!
        assert_not file.exist?
        FileUtils.touch(file, mtime: 1.minute.from_now.to_time)
        StatsCache.refresh!
        assert file.exist?
      end
    end
  end

  test "dashboard counts follow an edit" do
    get "/admin/api/dashboard"
    assert_equal 1, response.parsed_body["sites"]["hidden"]
    edit({ hidden: true })
    get "/admin/api/dashboard"
    assert_equal 2, response.parsed_body["sites"]["hidden"]
  end
end
