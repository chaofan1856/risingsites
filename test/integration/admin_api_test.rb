require "test_helper"

class AdminApiTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def sign_in(password: "admin")
    post "/admin/api/session", params: { email: "admin", password: password }, as: :json
  end

  test "the API is closed until sign-in" do
    %w[dashboard sites claims subscribers ads emails seo_pages settings/site].each do |path|
      get "/admin/api/#{path}"
      assert_response :unauthorized, path
    end
    sign_in(password: "wrong")
    assert_response :unauthorized
    get "/admin/api/dashboard"
    assert_response :unauthorized
  end

  test "after sign-in every section loads" do
    sign_in
    assert_response :success
    %w[session meta dashboard sites claims subscribers ads emails seo_pages settings/site settings/mail settings/seo settings/analytics].each do |path|
      get "/admin/api/#{path}"
      assert_response :success, path
    end
    get "/admin/api/sites/#{@github.id}"
    assert_response :success
  end

  test "editing a site locks it against the crawler" do
    sign_in
    patch "/admin/api/sites/#{@github.id}", params: { site: { name: "GitHub (edited)", country: "us" } }, as: :json
    assert_response :success
    @github.reload
    assert_equal "GitHub (edited)", @github.name
    assert_equal "US", @github.country
    assert @github.reviewed_at
    patch "/admin/api/sites/#{@github.id}", params: { site: { country: "USA" } }, as: :json
    assert_response :unprocessable_content
  end

  test "hiding a site takes it off the boards" do
    sign_in
    patch "/admin/api/sites/#{@github.id}", params: { site: { hidden: true } }, as: :json
    get "/top"
    assert_not_includes response.body, "github.com"
  end

  test "settings are checked before they are saved, and secrets are never sent back" do
    sign_in
    patch "/admin/api/settings/analytics", params: { settings: { "analytics.ga_measurement_id" => "UA-123" } }, as: :json
    assert_response :unprocessable_content
    patch "/admin/api/settings/mail", params: { settings: { "mail.resend_api_key" => "re_secret_value", "mail.from" => "RisingSites <a@b.co>" } }, as: :json
    assert_response :success
    assert_not_includes response.body, "re_secret_value"
    assert_equal "re_secret_value", Setting.find_by(key: "mail.resend_api_key").secret
    assert_not_includes Setting.connection.select_value("SELECT secret FROM settings WHERE key = 'mail.resend_api_key'"), "re_secret_value", "stored encrypted"
  end

  test "ads: invalid ones are refused, live ones show on the site" do
    sign_in
    post "/admin/api/ads", params: { ad: { slot: "board_inline", advertiser: "", url: "nope" } }, as: :json
    assert_response :unprocessable_content
    post "/admin/api/ads", params: { ad: { slot: "board_inline", advertiser: "Acme", url: "https://acme.example", title: { zh: "Acme 广告" }, body: { zh: "试试看" } } }, as: :json
    assert_response :created
    get "/top"
    assert_includes response.body, "Acme 广告"
  end

  test "signing out closes the API" do
    sign_in
    delete "/admin/api/session", as: :json
    get "/admin/api/dashboard"
    assert_response :unauthorized
  end

  test "the admin console page itself opens" do
    get "/admin"
    assert_response :success
    get "/admin/sites"
    assert_response :success
  end
end
