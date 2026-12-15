require "test_helper"

class LoginTest < ActionDispatch::IntegrationTest
  setup do
    build_world
    ActionMailer::Base.deliveries.clear
  end

  SAME = { "Sec-Fetch-Site" => "same-origin" }.freeze

  def sign_up(address = "reader@example.com", password: "correct horse", return_to: nil)
    post "/signup", params: { email: address, password: password, return_to: return_to }.compact, headers: SAME
  end

  def log_in(address = "reader@example.com", password: "correct horse", return_to: nil)
    post "/login", params: { email: address, password: password, return_to: return_to }.compact, headers: SAME
  end

  # A signed-in account (made on the spot if needed).
  def sign_in_as(address = "reader@example.com")
    User.find_by(email: address) || User.create!(email: address, password: "correct horse")
    log_in(address)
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

  test "login and sign-up pages: password forms, Google only when configured, no indexing" do
    get "/login"
    assert_response :success
    assert_select "form[action='/login'] input[type=password][autocomplete='current-password']"
    assert_select "a[href='/signup']"
    assert_select "a[href='/password/forgot']"
    assert_includes response.body, %(name="robots" content="noindex")
    assert_not_includes response.body, "/login/google"
    get "/signup"
    assert_select "form[action='/signup'] input[type=password][autocomplete='new-password'][minlength='8']"
    assert_select ".login-pitch", 1, "the blue panel is back"
    get "/en/signup"
    assert_select "h2", "Sign up free"
  end

  test "sign up with email and password: signed in straight away, no email sent" do
    assert_difference -> { User.count }, 1 do
      sign_up("New.Person@Example.com")
    end
    assert_redirected_to "/account?welcome=1"
    assert_empty ActionMailer::Base.deliveries
    user = User.last
    assert_equal "new.person@example.com", user.email
    assert_not_equal "correct horse", user.password_digest
    get "/account"
    assert_includes response.body, "new.person@example.com"
    assert_equal "private, no-store", response.headers["Cache-Control"]
  end

  test "sign-up refuses short passwords, bad or taken emails, bots and other sites" do
    sign_up("a@example.com", password: "short")
    assert_response :unprocessable_content
    assert_includes response.body, "密码至少要 8 位"
    sign_up("nope")
    assert_response :unprocessable_content
    User.create!(email: "taken@example.com", password: "correct horse")
    sign_up("Taken@example.com")
    assert_includes response.body, "这个邮箱已经注册过了"
    post "/signup", params: { email: "bot@example.com", password: "correct horse", website: "x" }, headers: SAME
    post "/signup", params: { email: "x@example.com", password: "correct horse" }, headers: { "Sec-Fetch-Site" => "cross-site" }
    assert_response :forbidden
    assert_equal ["taken@example.com"], User.pluck(:email)
  end

  test "log in: right password works, wrong one doesn't, Google-only accounts are told what to do" do
    User.create!(email: "reader@example.com", password: "correct horse")
    log_in("reader@example.com", password: "wrong one")
    assert_response :unprocessable_content
    assert_includes response.body, "邮箱或密码不对"
    log_in("nobody@example.com")
    assert_includes response.body, "邮箱或密码不对"
    User.create!(email: "gina@example.com", google_uid: "g-1")
    log_in("gina@example.com")
    assert_includes response.body, "用 Google 注册的"
    log_in("Reader@Example.com")
    assert_redirected_to "/account?welcome=1"
    assert_equal 1, User.find_by(email: "reader@example.com").sign_in_count
  end

  test "after logging in or signing up from a locked page, back to that page" do
    sign_up(return_to: "/trending?page=2")
    assert_redirected_to "/trending?page=2"
    post "/logout", headers: SAME
    log_in(return_to: "//evil.example/x")
    assert_redirected_to "/account?welcome=1"
  end

  test "forgotten password: email link sets a new one, works once, same answer for unknown emails" do
    user = User.create!(email: "reader@example.com", password: "old password")
    post "/password/forgot", params: { email: "nobody@example.com" }, headers: SAME
    assert_redirected_to "/password/sent"
    assert_empty ActionMailer::Base.deliveries
    post "/en/password/forgot", params: { email: "Reader@example.com" }, headers: SAME
    assert_redirected_to "/en/password/sent"
    mail = ActionMailer::Base.deliveries.last
    assert_equal "Reset your RisingSites password", mail.subject
    path = mail.html_part.body.decoded[%r{/en/password/reset/[^"<\s]+}]
    get path
    assert_select "input[type=password][autocomplete='new-password']"
    patch path, params: { password: "short" }, headers: SAME
    assert_response :unprocessable_content
    patch path, params: { password: "brand new pass" }, headers: SAME
    assert_redirected_to "/en/account?reset=1"
    assert user.reload.authenticate("brand new pass")
    get path
    assert_includes response.body, "This link has expired"
  end

  test "account page: change password with the current one, other devices sign out" do
    sign_in_as("me@example.com")
    old = cookies[:rs_user]
    patch "/account/password", params: { current_password: "nope", password: "another one" }, headers: SAME
    assert_includes response.body, "当前密码不对"
    patch "/account/password", params: { current_password: "correct horse", password: "another one" }, headers: SAME
    assert_redirected_to "/account?password=1#password"
    assert User.find_by(email: "me@example.com").authenticate("another one")
    cookies[:rs_user] = old
    get "/account"
    assert_redirected_to %r{/login}, "the cookie from before the change no longer works"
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

end
