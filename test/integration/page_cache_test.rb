require "test_helper"

class PageCacheTest < ActionDispatch::IntegrationTest
  setup do
    build_world
    @old_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new # the test env normally caches nothing
  end

  teardown { Rails.cache = @old_cache }

  test "list pages are served from the cache the second time" do
    get "/top"
    assert_equal "miss", response.headers["X-Page-Cache"]
    get "/top"
    assert_equal "hit", response.headers["X-Page-Cache"]
    assert_includes response.body, "github.com"
    assert_match(/s-maxage=900/, response.headers["Cache-Control"])
  end

  test "each language and filter is its own copy; unknown parameters are never stored" do
    get "/top"
    get "/en/top"
    assert_equal "miss", response.headers["X-Page-Cache"]
    get "/top?category=ai"
    assert_equal "miss", response.headers["X-Page-Cache"]
    assert_not_includes response.body, "github.com"
    get "/top?utm_source=x"
    assert_nil response.headers["X-Page-Cache"]
    get "/top?utm_source=x"
    assert_nil response.headers["X-Page-Cache"]
  end

  test "an admin change shows at once" do
    get "/top"
    get "/top"
    assert_equal "hit", response.headers["X-Page-Cache"]
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    patch "/admin/api/sites/#{@github.id}", params: { site: { hidden: true } }, as: :json
    get "/top"
    assert_equal "miss", response.headers["X-Page-Cache"]
    assert_not_includes response.body, "github.com"
  end

  test "errors, downloads and personal pages are not cached" do
    get "/countries/zz"
    get "/top.csv"
    assert_nil response.headers["X-Page-Cache"]
    get "/following?d=github.com"
    assert_nil response.headers["X-Page-Cache"]
    get "/search?q=git"
    assert_nil response.headers["X-Page-Cache"]
  end
end
