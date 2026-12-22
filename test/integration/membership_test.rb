require "test_helper"

class MembershipTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  # Stands in for Stripe: remembers sessions and subscriptions, and every call made.
  class FakeStripe
    attr_reader :calls, :sessions, :subs
    attr_accessor :down

    def initialize
      @calls = []
      @sessions = {}
      @subs = {}
    end

    def get(path, _params = {}) = answer(:get, path) { find(path) }

    def post(path, params = {})
      answer(:post, path, params) do
        case path
        when "/checkout/sessions"
          raise missing if params[:customer] == "cus_gone"
          id = "cs_test_#{@sessions.size + 1}"
          @sessions[id] = { "id" => id, "status" => "open", "url" => "https://checkout.stripe.com/c/#{id}", "client_reference_id" => params[:client_reference_id].to_s }
        when %r{/expire\z} then find(path.delete_suffix("/expire")).merge!("status" => "expired")
        when "/billing_portal/sessions" then { "url" => "https://billing.stripe.com/p/1" }
        when "/webhook_endpoints" then { "id" => "we_1", "secret" => "whsec_new" }
        when "/billing_portal/configurations" then { "id" => "bpc_new" }
        end
      end
    end

    def delete(path) = answer(:delete, path) { find(path).merge!("status" => "canceled") }

    def pay(session_id, sub_id: "sub_1", interval: "month", until_time: 1.month.from_now)
      @subs[sub_id] = { "id" => sub_id, "status" => "active", "customer" => "cus_1", "cancel_at_period_end" => false,
                        "metadata" => { "user_id" => @sessions[session_id]["client_reference_id"] },
                        "items" => { "data" => [ { "current_period_end" => until_time.to_i, "price" => { "recurring" => { "interval" => interval } } } ] } }
      @sessions[session_id].merge!("status" => "complete", "subscription" => sub_id)
    end

    private

    def missing = StripeClient::Error.new("Stripe 404: no such thing", "resource_missing")

    def find(path)
      return { "data" => [ { "id" => "we_old", "url" => "https://www.example.com/stripe/webhook" }, { "id" => "we_other", "url" => "https://other.example/x" } ] } if path == "/webhook_endpoints"
      return {} if path.start_with?("/webhook_endpoints/")
      (@sessions[path[%r{/checkout/sessions/(\w+)}, 1]] || @subs[path[%r{/subscriptions/(\w+)}, 1]]) or raise missing
    end

    def answer(verb, path, params = nil)
      raise StripeClient::Error, "down" if down
      @calls << [ verb, path, params ]
      yield
    end
  end

  setup do
    build_world
    @stripe = stripe = FakeStripe.new
    @real = Billing.method(:client)
    Billing.define_singleton_method(:client) { stripe }
    Setting.update_all_from({ "billing.on" => true, "billing.stripe_secret_key" => "sk_test_abc", "billing.stripe_webhook_secret" => "whsec_1",
                              "billing.portal_id" => "bpc_1", "mail.resend_api_key" => "re_x" })
    @user = User.create!(email: "m@example.com", password: "correct horse", locale: "en")
  end

  teardown { real = @real; Billing.define_singleton_method(:client) { real.call } }

  def sign_in = post("/login", params: { email: "m@example.com", password: "correct horse" }, headers: same_origin)

  def join!(interval = "month")
    post "/membership/checkout", params: { interval: interval }, headers: same_origin
    id = @stripe.sessions.keys.last
    @stripe.pay(id, interval: interval)
    get "/membership/done", params: { session_id: id }
    @user.reload
  end

  def webhook(type, object, secret: "whsec_1", at: Time.current.to_i)
    body = { type: type, data: { object: object } }.to_json
    sig = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{at}.#{body}")
    post "/stripe/webhook", params: body, headers: { "Content-Type" => "application/json", "Stripe-Signature" => "t=#{at},v1=#{sig}", "User-Agent" => "Stripe/1.0 (+https://stripe.com/docs/webhooks)" }
  end

  test "nothing of the plan shows while it isn't for sale" do
    Setting.update_all_from({ "billing.show" => false })
    [ { "billing.on" => false }, { "billing.on" => true, "billing.portal_id" => "" } ].each do |off|
      Setting.update_all_from(off)
      get "/membership"
      assert_response :not_found
      get "/about"
      assert_no_match(%r{href="/membership"}, response.body)
      get "/terms"
      assert_no_match(/id="membership"/, response.body)
    end
  end

  test "before it is for sale the plan is presented, but can't be bought or used" do
    Setting.update_all_from({ "billing.on" => false })
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      get "#{prefix}/membership"
      assert_response :success
      assert_no_match(/translation missing|translation_missing|membership\/checkout|account\/alerts/i, response.body)
      assert_match(/<button[^>]*disabled/, response.body)
      get prefix.presence || "/"
      assert_operator response.body.scan(%r{href="#{prefix}/membership"}).size, :>=, 4, "both menus, homepage and footer"
    end
    get "/sites/github.com"
    assert_match(%r{class="btn ghost"[^>]*href="/membership"|href="/membership"[^>]*class="btn ghost"|rel="nofollow"[^>]*href="/membership"}, response.body)
    get "/sitemaps/pages.xml"
    assert_includes response.body, "/membership<"
    sign_in
    get "/account/alerts"
    assert_response :not_found
    post "/membership/checkout", params: { interval: "month" }, headers: same_origin
    assert_response :not_found
    assert_empty @stripe.calls
    get "/terms"
    assert_no_match(/id="membership"/, response.body)
  end

  test "the plan, terms and privacy pages in every language" do
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      %w[membership terms privacy].each do |page|
        get "#{prefix}/#{page}"
        assert_response :success, "#{prefix}/#{page}"
        assert_no_match(/translation missing|translation_missing/i, response.body)
        assert_includes response.body, page == "membership" ? "$9" : 'id="membership"'
      end
    end
  end

  test "buying needs an account, goes to Stripe, and opens the plan on return" do
    post "/membership/checkout", params: { interval: "month" }, headers: same_origin
    assert_redirected_to "/login?return_to=%2Fmembership"
    sign_in
    post "/membership/checkout", params: { interval: "week" }, headers: same_origin
    assert_empty @stripe.sessions
    post "/membership/checkout", params: { interval: "year" }, headers: same_origin
    assert_redirected_to "https://checkout.stripe.com/c/cs_test_1"
    price = @stripe.calls.last[2][:line_items][0][:price_data]
    assert_equal [ 9000, "usd", "year" ], [ price[:unit_amount], price[:currency], price[:recurring][:interval] ]
    get "/membership/done", params: { session_id: "cs_test_1" }
    assert_response :success
    assert_not @user.reload.member?, "not paid yet"
    @stripe.pay("cs_test_1", interval: "year")
    get "/membership/done", params: { session_id: "cs_test_1" }
    assert @user.reload.member?
    assert_equal "year", @user.membership.interval
    get "/account"
    assert_response :success
    assert_match(/no-store/, response.headers["Cache-Control"])
  end

  test "someone else's payment opens nothing for me" do
    other = User.create!(email: "o@example.com", password: "correct horse")
    @stripe.sessions["cs_test_9"] = { "id" => "cs_test_9", "client_reference_id" => other.id.to_s }
    @stripe.pay("cs_test_9")
    sign_in
    get "/membership/done", params: { session_id: "cs_test_9" }
    assert_not @user.reload.member?
  end

  test "two payment pages can't both be paid" do
    sign_in
    2.times { post "/membership/checkout", params: { interval: "month" }, headers: same_origin }
    assert_equal %w[expired open], @stripe.sessions.values.map { |s| s["status"] }
    # Paid, but the news never arrived: the next try picks it up instead of charging again.
    @stripe.pay("cs_test_2")
    post "/membership/checkout", params: { interval: "month" }, headers: same_origin
    assert_redirected_to "/account#membership"
    assert_equal 2, @stripe.sessions.size
    assert @user.reload.member?
  end

  test "webhooks: signed ones count, forged, old or unsigned ones don't" do
    sign_in
    post "/membership/checkout", params: { interval: "month" }, headers: same_origin
    @stripe.pay("cs_test_1")
    sub = { object: "subscription", id: "sub_1" }
    webhook("customer.subscription.created", sub, secret: "whsec_wrong")
    assert_response :bad_request
    webhook("customer.subscription.created", sub, at: 10.minutes.ago.to_i)
    assert_response :bad_request
    post "/stripe/webhook", params: "{}", headers: { "Content-Type" => "application/json" }
    assert_response :bad_request
    assert_not @user.reload.member?
    webhook("customer.subscription.created", sub)
    assert_response :success
    assert @user.reload.member?
    # Cancelled: works until the end of the period, then closes.
    @stripe.subs["sub_1"]["cancel_at_period_end"] = true
    webhook("customer.subscription.updated", sub)
    assert @user.reload.member?
    assert @user.membership.cancels
    @stripe.subs["sub_1"]["status"] = "canceled"
    webhook("customer.subscription.deleted", sub)
    assert_not @user.reload.member?
    @stripe.down = true
    webhook("customer.subscription.updated", sub)
    assert_response :service_unavailable, "Stripe tries again later"
  end

  test "an old subscription ending doesn't close the new one" do
    sign_in
    join!
    @user.membership.apply!({ "id" => "sub_0", "status" => "canceled" }, "cus_1")
    assert @user.reload.member?
  end

  test "a customer Stripe doesn't know (test keys before) starts over" do
    Membership.create!(user: @user, customer_id: "cus_gone", subscription_id: "sub_gone", status: "canceled")
    sign_in
    post "/membership/checkout", params: { interval: "month" }, headers: same_origin
    assert_redirected_to "https://checkout.stripe.com/c/cs_test_1"
    assert_equal "m@example.com", @stripe.calls.last[2][:customer_email]
  end

  test "Stripe down: a friendly page, nothing charged" do
    sign_in
    @stripe.down = true
    post "/membership/checkout", params: { interval: "month" }, headers: same_origin
    assert_response :service_unavailable
  end

  test "alert emails can be stopped from the email, without signing in" do
    token = @user.generate_token_for(:stop_alerts)
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      get "#{prefix}/alerts/stop/#{token}"
      assert_response :success
      assert_no_match(/translation missing|translation_missing/i, response.body)
    end
    assert @user.reload.alert_emails, "opening the link isn't enough: mail scanners do that"
    post "/alerts/stop/#{token}", params: { "List-Unsubscribe" => "One-Click" }
    assert_response :success
    assert_not @user.reload.alert_emails
    get "/alerts/stop/nonsense"
    assert_response :not_found
    sign_in
    patch "/account/alerts", headers: same_origin
    assert @user.reload.alert_emails
  end

  test "a free account watches one site; the paid list shows a sample" do
    sign_in
    post "/account/alerts", params: { domain: "github.com" }, headers: same_origin
    assert_redirected_to "/account/alerts"
    post "/account/alerts", params: { domain: @jp[0].domain }, headers: same_origin
    assert_response :unprocessable_content
    assert_equal 1, @user.watches.count
    ([ @github, @fresh ] + @jp.first(3)).each { |s| PaidStart.create!(site: s, providers: [ "Stripe" ]) }
    get "/account/new-paid-sites"
    assert_equal 3, response.body.scan('class="pay"').size
    join!
    get "/account/new-paid-sites"
    assert_equal 5, response.body.scan('class="pay"').size
    patch "/account/new-paid-sites", params: { digest: "0" }, headers: same_origin
    assert_not @user.membership.reload.digest
  end

  test "a watched site's page shows prices, health check and changes, to its owner only" do
    sign_in
    w = @user.watches.create!(site: @github)
    get "/account/alerts/#{w.id}"
    assert_response :success
    SiteCheck.create!(site: @github, status: "ok", checked_at: 1.hour.ago, price_url: "https://github.com/pricing", seen: { prices: [ "$4", "$21" ] },
                      audit: SiteAudit::CHECKS.to_h { |c| [ c, c == "h1" ? false : (c == "image_alt" ? nil : true) ] })
    SiteChange.create!(site: @github, kind: "prices", details: { added: [ "$5" ], removed: [ "$4" ] })
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      %W[alerts/#{w.id} new-paid-sites alerts].each do |page|
        get "#{prefix}/account/#{page}"
        assert_response :success
        assert_no_match(/translation missing|translation_missing|%\{/i, response.body)
      end
      get "#{prefix}/account/alerts/#{w.id}"
      assert_includes response.body, "$21"
      assert_includes response.body, "92"
    end
    other = User.create!(email: "o@example.com", password: "correct horse").watches.create!(site: @fresh)
    get "/account/alerts/#{other.id}"
    assert_redirected_to "/account/alerts"
  end

  test "any public site can be watched, and is looked at right away" do
    sign_in
    real = SiteLookup.method(:resolves?)
    SiteLookup.define_singleton_method(:resolves?) { |d| d == "my-small-shop.com" }
    assert_enqueued_with(job: FirstLookJob) { post "/account/alerts", params: { domain: "https://www.my-small-shop.com/about" }, headers: same_origin }
    site = @user.watches.first.site
    assert_equal "my-small-shop.com", site.domain
    assert_not Site.visible.exists?(site.id), "not on any board"
    [ "/account/alerts", "/account/alerts/#{@user.watches.first.id}" ].each { |u| get u; assert_match(/data-refresh/, response.body, u) }
    SiteCheck.create!(site: site, status: "ok", checked_at: Time.current)
    [ "/account/alerts", "/account/alerts/#{@user.watches.first.id}" ].each { |u| get u; assert_no_match(/data-refresh/, response.body, u) }
    join!
    get "/account/alerts/#{@user.watches.first.id}"
    assert_match(/data-refresh/, response.body, "a member still waits for the whole-site check")
    [ "adult.example", "spam.example", "hidden.example", "nosuch.example", "localhost", "10.0.0.1", "" ].each do |d|
      post "/account/alerts", params: { domain: d }, headers: same_origin
      assert_response :unprocessable_content, d
    end
  ensure
    SiteLookup.define_singleton_method(:resolves?) { |d| real.call(d) }
  end

  test "choosing which alerts to email" do
    sign_in
    @user.watches.create!(site: @github)
    patch "/account/alerts", params: { choose: 1, kinds: %w[prices status bogus] }, headers: same_origin
    assert_equal %w[pages content design payment tech], @user.reload.muted_alerts
    get "/account/alerts"
    assert_equal 2, response.body.scan(/name="kinds\[\]"[^>]*checked/).size
    patch "/account/alerts", params: { choose: 1 }, headers: same_origin
    assert_equal SiteChange::ALERTS.keys, @user.reload.muted_alerts
    assert_equal SiteChange::KINDS.sort, SiteChange::ALERTS.values.flatten.sort
  end

  test "whole-site check, comparison and downloads are for members" do
    sign_in
    w = @user.watches.create!(site: @github)
    SiteCheck.create!(site: @github, status: "ok", checked_at: 1.hour.ago, price_url: "https://github.com/pricing", seen: { prices: [ "$4" ], tech: [ "Next.js" ], payment: [ "Stripe" ], description: "Code" })
    SiteScan.create!(site: @github, map_pages: 1234, scanned_at: 1.day.ago, report: { status: "ok", pages: 50, problems: { broken: { count: 2, urls: [ "https://github.com/old%20page", "https://github.com/x" ] } } })
    SiteChange.create!(site: @github, kind: "pages", details: { count: 7, urls: (1..7).map { |i| "https://github.com/blog/#{i}" } })
    SiteChange.create!(site: @github, kind: "tech", details: { added: [ "Hotjar" ], removed: [ "=Crisp" ] })
    PaidStart.create!(site: @github, providers: [ "Stripe" ])
    get "/account/alerts/#{w.id}"
    assert_no_match(/old page/, response.body)
    get "/account/compare"
    assert_no_match(/<table/, response.body)
    csvs = [ "/account/alerts.csv", "/account/alerts/#{w.id}.csv", "/account/new-paid-sites.csv" ]
    csvs.each { |c| get c; assert_redirected_to "/membership", c }
    join!
    v = @user.watches.create!(site: @fresh)
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      get "#{prefix}/account/alerts/#{w.id}"
      assert_includes response.body, "old page"
      assert_includes response.body, "/blog/5 …"
      assert_no_match(/translation missing|translation_missing|%\{/i, response.body)
      get "#{prefix}/account/compare", params: { ids: [ w.id, v.id, 999_999 ] }
      assert_response :success
      assert_match(/1.{0,6}234/, response.body)
      assert_no_match(/translation missing|translation_missing|%\{/i, response.body)
    end
    csvs.each { |c| get c; assert_response :success, c; assert_equal "text/csv", response.media_type; assert_includes response.body, "github.com" }
    get csvs[0]
    assert_match(/no-store|private/, response.headers["Cache-Control"])
    other = User.create!(email: "o@example.com", password: "correct horse").watches.create!(site: @jp[0])
    get "/account/alerts/#{other.id}.csv"
    assert_redirected_to "/account/alerts"
  end

  test "the alert list: listed sites only, up to the limit" do
    sign_in
    get "/account/alerts"
    assert_response :success
    join!
    %w[https://www.github.com/ github.com].each { |d| post "/account/alerts", params: { domain: d }, headers: same_origin }
    assert_equal [ @github.id ], @user.watches.pluck(:site_id)
    %w[adult.example nosuch.example].each do |d|
      post "/account/alerts", params: { domain: d }, headers: same_origin
      assert_response :unprocessable_content
    end
    SiteChange.create!(site: @github, kind: "payment", details: { added: [ "Stripe" ], removed: [] })
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      get "#{prefix}/account/alerts"
      assert_response :success
      assert_no_match(/translation missing|translation_missing/i, response.body)
    end
    now = @user.watches.first
    other = User.create!(email: "o@example.com", password: "correct horse").watches.create!(site: @jp[0])
    delete "/account/alerts/#{other.id}", headers: same_origin
    assert Watch.exists?(other.id), "someone else's"
    delete "/account/alerts/#{now.id}", headers: same_origin
    assert_empty @user.watches.reload
    (Billing::MAX_WATCHES - 22).times { |i| make_site("w#{i}.example", name: "W #{i}", category: "dev", base_rank: 9_000 + i) }
    Site.visible.where.not(domain: "github.com").limit(Billing::MAX_WATCHES).each { |s| @user.watches.create!(site: s) }
    post "/account/alerts", params: { domain: "github.com" }, headers: same_origin
    assert_response :unprocessable_content
  end

  test "deleting the account ends the plan first, and waits if that fails" do
    sign_in
    join!
    @user.watches.create!(site: @github)
    @stripe.down = true
    delete "/account", headers: same_origin
    assert_response :service_unavailable
    assert User.exists?(@user.id)
    @stripe.down = false
    delete "/account", headers: same_origin
    assert_not User.exists?(@user.id)
    assert_equal "canceled", @stripe.subs["sub_1"]["status"]
    assert_equal 0, Membership.count + Watch.count
  end

  test "console: settings are checked, a new key needs connecting again" do
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    get "/admin/api/billing"
    assert_response :success
    assert_no_match(/sk_test|whsec/, response.body)
    assert response.parsed_body["ready"]
    [ { "billing.stripe_secret_key" => "pk_test_1" }, { "billing.price_month" => "0" }, { "billing.price_year" => "9.5" } ].each do |bad|
      patch "/admin/api/settings/billing", params: { settings: bad }, as: :json
      assert_response :unprocessable_content
    end
    patch "/admin/api/settings/billing", params: { settings: { "billing.stripe_secret_key" => "sk_live_xyz" } }, as: :json
    assert_response :success
    assert_not Billing.ready?
    post "/admin/api/billing/connect", as: :json
    assert_response :unprocessable_content, "http address"
    https!
    host! "www.example.com"
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    post "/admin/api/billing/connect", as: :json
    assert_response :success
    assert_includes @stripe.calls.map { |v, path, _| [ v, path ] }, [ :delete, "/webhook_endpoints/we_old" ]
    assert_not_includes @stripe.calls.map { |v, path, _| [ v, path ] }, [ :delete, "/webhook_endpoints/we_other" ]
    Current.reset
    assert Billing.ready?
  end
end
