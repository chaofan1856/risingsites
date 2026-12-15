require "test_helper"

class LoginTest < ActionDispatch::IntegrationTest
  setup do
    build_world
    ActionMailer::Base.deliveries.clear
  end

  def email_login(address = "reader@example.com", return_to: nil)
    post "/login/email", params: { email: address, return_to: return_to }.compact, headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_redirected_to "/login/sent"
    mail = ActionMailer::Base.deliveries.last
    token = mail.html_part.body.decoded[%r{/login/link/([^"<\s]+)}, 1]
    [mail, token]
  end

  def sign_in_as(address = "reader@example.com")
    _, token = email_login(address)
    post "/login/link/#{token}", headers: { "Sec-Fetch-Site" => "same-origin" }
    User.find_by(email: address)
  end

  def with_google(claims: nil, error: nil)
    orig = %i[ready? claims client_id].to_h { |m| [m, GoogleAuth.method(m)] }
    GoogleAuth.define_singleton_method(:ready?) { true }
    GoogleAuth.define_singleton_method(:client_id) { "test-client.apps.googleusercontent.com" }
    GoogleAuth.define_singleton_method(:claims) { |**| error ? raise(GoogleAuth::Error, error) : claims }
    yield
  ensure
    orig.each { |m, fn| GoogleAuth.define_singleton_method(m, fn) }
  end

  test "login page: email form, Google only when configured, no indexing" do
    get "/login"
    assert_response :success
    assert_includes response.body, "登录或注册"
    assert_includes response.body, %(name="robots" content="noindex")
    assert_not_includes response.body, "/login/google"
    get "/en/login"
    assert_includes response.body, "Email me a login link"
  end

  test "email link: sent in the reader's language, opens a page, works once, keeps them signed in" do
    mail, token = email_login("Reader@Example.com")
    assert_equal ["reader@example.com"], mail.to
    assert_equal "你的飞网登录链接", mail.subject
    get "/login/link/#{token}"
    assert_includes response.body, "reader@example.com"
    assert_nil cookies[:rs_user].presence, "opening the link page alone doesn't sign in (mail scanners)"
    post "/login/link/#{token}", headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_redirected_to "/account?welcome=1"
    assert cookies[:rs_user].present?
    get "/account"
    assert_includes response.body, "reader@example.com"
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal 1, User.find_by(email: "reader@example.com").sign_in_count
    # The same link a second time no longer works.
    get "/login/link/#{token}"
    assert_includes response.body, "链接已失效"
  end

  test "bad addresses, bots and floods don't get mail" do
    post "/login/email", params: { email: "nope" }, headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_response :unprocessable_content
    post "/login/email", params: { email: "bot@example.com", website: "x" }, headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_empty ActionMailer::Base.deliveries
    post "/login/email", params: { email: "a@example.com" }, headers: { "Sec-Fetch-Site" => "cross-site" }
    assert_response :forbidden
  end

  test "after logging in from a locked page, back to that page" do
    _, token = email_login(return_to: "/trending?page=2")
    post "/login/link/#{token}", headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_redirected_to "/trending?page=2"
    _, token = email_login("other@example.com", return_to: "//evil.example/x")
    post "/login/link/#{token}", headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_redirected_to "/account?welcome=1"
  end

  test "Google: state must match, then the account is made or matched" do
    claims = { "sub" => "g-123", "email" => "gina@example.com", "email_verified" => true, "name" => "Gina", "picture" => "https://lh3.googleusercontent.com/a/x" }
    with_google(claims: claims) do
      get "/login"
      assert_includes response.body, "/login/google"
      get "/en/login/google", params: { return_to: "/en/top" }
      assert_match %r{\Ahttps://accounts\.google\.com/o/oauth2/v2/auth\?}, response.location
      state = Rack::Utils.parse_query(URI(response.location).query)["state"]
      get "/auth/google/callback", params: { state: "wrong", code: "c" }
      assert_redirected_to "/en/login?failed=1"
      assert_nil User.find_by(google_uid: "g-123")

      get "/en/login/google", params: { return_to: "/en/top" }
      state = Rack::Utils.parse_query(URI(response.location).query)["state"]
      get "/auth/google/callback", params: { state: state, code: "c" }
      assert_redirected_to "/en/top"
      u = User.find_by(google_uid: "g-123")
      assert_equal ["gina@example.com", "Gina", "en"], [u.email, u.name, u.locale]
      get "/en/account"
      assert_includes response.body, "Google login"
    end
    with_google(error: "token 400") do
      get "/login/google"
      state = Rack::Utils.parse_query(URI(response.location).query)["state"]
      get "/auth/google/callback", params: { state: state, code: "c" }
      assert_redirected_to "/login?failed=1"
    end
  end

  test "Google token checks" do
    payload = Base64.urlsafe_encode64({ iss: "https://accounts.google.com", aud: "id", exp: 1.hour.from_now.to_i, nonce: "n", email_verified: true, sub: "1" }.to_json, padding: false)
    assert_equal "1", GoogleAuth.decode("h.#{payload}.s")["sub"]
    assert_raises(GoogleAuth::Error) { GoogleAuth.decode("garbage") }
  end

  test "locked without an account: board pages after the first, older history, CSV" do
    55.times { |i| make_site("riser#{i}.example", name: "Riser #{i}", category: "dev", base_rank: 20_000 + i * 100, growth: 1.3) }
    months = (0..14).map { |i| Date.new(2025, 9, 1) >> i }
    make_site("longhist.example", name: "Long History", category: "dev", base_rank: 9_000, growth: 1.02, months: months)

    get "/trending", params: { page: 2 }
    assert_includes response.body, "登录后查看完整榜单"
    assert_not_includes response.body, "board-table"
    get "/trending"
    assert_not_includes response.body, "登录后查看完整榜单"
    get "/sites/longhist.example"
    assert_includes response.body, "登录后查看全部 15 个月的数据"
    assert_equal 12, css_select("table.history tbody tr").size
    get "/top.csv"
    assert_redirected_to %r{/login\?return_to=%2Ftop\.csv}

    sign_in_as
    get "/trending", params: { page: 2 }
    assert_not_includes response.body, "登录后查看完整榜单"
    assert_includes response.body, "board-table"
    assert_equal "private, no-store", response.headers["Cache-Control"]
    get "/sites/longhist.example"
    assert_not_includes response.body, "登录后查看全部"
    assert_equal 15, css_select("table.history tbody tr").size
    get "/top.csv"
    assert_equal "text/csv", response.media_type
  end

  test "header shows who is signed in; sign out, everywhere, delete" do
    get "/"
    assert_includes response.body, %(class="login-btn")
    user = sign_in_as("me@example.com")
    get "/"
    assert_includes response.body, %(class="account-btn")
    old = cookies[:rs_user]
    post "/account/sign-out-everywhere", headers: { "Sec-Fetch-Site" => "same-origin" }
    cookies[:rs_user] = old
    get "/account"
    assert_redirected_to %r{/login}, "the old cookie no longer works"
    User.update_all(login_sent_at: nil) # a new link may be asked for right away in this test
    sign_in_as("me@example.com")
    delete "/account", headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_nil User.find_by(id: user.id)
    assert cookies[:rs_user].blank?
  end

  test "admin lists and deletes users" do
    user = sign_in_as("listed@example.com")
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    get "/admin/api/users", as: :json
    assert_equal ["listed@example.com"], response.parsed_body["items"].map { _1["email"] }
    assert_equal 1, response.parsed_body.dig("counts", "all")
    delete "/admin/api/users/#{user.id}", as: :json
    assert_response :no_content
    assert_equal 0, User.count
  end

  test "signing up is the same as logging in: /signup opens the login page, the first login makes the account" do
    get "/signup"
    assert_response :success
    assert_select "form[action='/login/email']"
    assert_select ".login-btn", text: /登录 \/ 注册/
    assert_difference -> { User.count }, 1 do
      post "/login/email", params: { email: "New.Person@Example.com" }, headers: { "Sec-Fetch-Site" => "same-origin" }
    end
    assert_equal "new.person@example.com", User.last.email
    get "/en/signup"
    assert_select ".login-btn", text: %r{Log in / Sign up}
  end

end
