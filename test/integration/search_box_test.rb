require "test_helper"

class SearchBoxTest < ActionDispatch::IntegrationTest
  setup { build_world }

  test "the home search box sends no ready-made list of domains" do
    get "/"
    assert_response :success
    assert_select "datalist#home-sites[data-sites*='github.com']"
    assert_select "datalist#home-sites option", 0
  end

  test "the compare box sends no ready-made list of domains" do
    get "/compare"
    assert_response :success
    assert_select "datalist#site-list option", 0
  end

  test "a site without a registration date gets a full sentence in its FAQ" do
    Site.find_by!(domain: "github.com").update_columns(registered_on: nil, crawled_at: 2.days.ago)
    get "/sites/github.com"
    assert_response :success
    assert_includes response.body, "暂时查不到这个域名的注册日期"
    assert_not_includes response.body, "注册于 ，"
  end
end
