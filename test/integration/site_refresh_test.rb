require "test_helper"

class SiteRefreshTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    build_world
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new # so the once-a-day guard can remember
  end

  teardown { Rails.cache = @cache }

  test "opening a site with old details reads it again in the background, once" do
    site = Site.find_by!(domain: "github.com")
    site.update_columns(crawled_at: 40.days.ago)
    assert_enqueued_with(job: SiteRefreshJob, args: [site.id]) { get "/sites/github.com" }
    assert_response :success
    assert_no_enqueued_jobs(only: SiteRefreshJob) { get "/sites/github.com" }
  end

  test "fresh details are left alone" do
    Site.find_by!(domain: "github.com").update_columns(crawled_at: 2.days.ago)
    assert_no_enqueued_jobs(only: SiteRefreshJob) { get "/sites/github.com" }
  end

  test "a ranked site's page offers to check it again" do
    Site.find_by!(domain: "github.com").update_columns(crawled_at: 2.days.ago)
    get "/sites/github.com"
    assert_select "#recheck form[action='/sites/github.com/recheck'] button"
  end
end
