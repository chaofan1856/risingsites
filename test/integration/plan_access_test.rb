require "test_helper"

# What someone without the plan can reach, page by page and by typing addresses, against
# what a member gets from the same data.
class PlanAccessTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    build_world
    Setting.update_all_from({ "billing.on" => true, "billing.stripe_secret_key" => "sk_test_abc", "billing.stripe_webhook_secret" => "whsec_1",
                              "billing.portal_id" => "bpc_1", "mail.resend_api_key" => "re_x" })
    @user = User.create!(email: "m@example.com", password: "correct horse", locale: "en")
    @sites = [ @github, @fresh, @jp[0], @jp[1] ]
    @sites.each_with_index do |s, i|
      SiteCheck.create!(site: s, status: "ok", checked_at: 1.hour.ago, price_url: "https://#{s.domain}/pricing", seen: { prices: [ "$90#{i}" ], tech: [ "Tool#{i}" ] },
                        audit: SiteAudit::CHECKS.to_h { |c| [ c, true ] })
      SiteScan.create!(site: s, map_pages: 77_700 + i, scanned_at: 1.day.ago, report: { status: "ok", pages: 50, problems: { broken: { count: 1, urls: [ "https://#{s.domain}/broken-#{i}" ] } } })
      PaidStart.create!(site: s, providers: [ "Stripe" ])
    end
  end

  def sign_in = post("/login", params: { email: "m@example.com", password: "correct horse" }, headers: same_origin)

  def plan(status: "active", until_time: 20.days.from_now)
    (@user.membership || @user.build_membership).update!(customer_id: "cus_1", subscription_id: "sub_1", status: status, interval: "month", paid_until: until_time, synced_at: Time.current)
  end

  def note(site, text) = SiteChange.create!(site: site, kind: "description", details: { from: "before", to: text })

  test "signed out: nothing of an account's pages" do
    w = @user.watches.create!(site: @github)
    %W[/account/alerts /account/alerts.csv /account/alerts/#{w.id} /account/alerts/#{w.id}.csv /account/compare /account/new-paid-sites /account/new-paid-sites.csv].each do |path|
      get path
      assert_response :see_other, path
      assert_match %r{/login}, response.location, path
    end
    post "/account/alerts", params: { domain: "github.com" }, headers: same_origin
    assert_equal 1, Watch.count
  end

  test "free and member see the same data differently" do
    sign_in
    w = @user.watches.create!(site: @github)
    note(@github, "text-of-github")
    paid = lambda do
      get "/account/alerts/#{w.id}"
      page = response.body
      get "/account/new-paid-sites"
      { homepage: page.include?("$900") && page.include?("Tool0") && page.include?("text-of-github"), whole_site: page.include?("broken-0"),
        starts: response.body.scan('class="pay"').size,
        csv: %W[/account/alerts.csv /account/alerts/#{w.id}.csv /account/new-paid-sites.csv].map { |c| get c; response.status } }
    end
    assert_equal({ homepage: true, whole_site: false, starts: 3, csv: [ 303, 303, 303 ] }, paid.call)
    plan
    assert_equal({ homepage: true, whole_site: true, starts: 4, csv: [ 200, 200, 200 ] }, paid.call)
    # Every way a plan ends or isn't paid closes it again.
    [ { status: "canceled" }, { status: "unpaid" }, { status: "incomplete" }, { status: "paused" }, { until_time: 4.days.ago } ].each do |ended|
      plan(**ended)
      assert_equal({ homepage: true, whole_site: false, starts: 3, csv: [ 303, 303, 303 ] }, paid.call, ended.inspect)
    end
  end

  test "after the plan ends only the first site stays open, the list is kept" do
    sign_in
    plan
    watches = @sites.map { |s| @user.watches.create!(site: s) }
    @sites.each_with_index { |s, i| note(s, "secret-#{i}") }
    get "/account/alerts"
    4.times { |i| assert_includes response.body, "secret-#{i}" }
    get "/account/compare", params: { ids: watches.map(&:id) }
    assert_includes response.body, "$903"

    plan(status: "canceled")
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      get "#{prefix}/account/alerts"
      assert_includes response.body, "secret-0"
      (1..3).each { |i| assert_not_includes response.body, "secret-#{i}", "#{prefix} list" }
      @sites.each { |s| assert_includes response.body, s.domain }
      assert_equal 1, response.body.scan(/class="site-cell"/).size, "only the open one links to its page"
      assert_no_match(/translation missing|translation_missing/i, response.body)
    end
    watches.drop(1).each_with_index do |w, i|
      get "/account/alerts/#{w.id}"
      assert_not_includes response.body, "$90#{i + 1}", "opened by address"
      assert_redirected_to "/membership"
    end
    get "/account/compare", params: { ids: watches.map(&:id) }
    assert_no_match(/\$90|777/, response.body)
    post "/account/alerts", params: { domain: @jp[2].domain }, headers: same_origin
    assert_response :unprocessable_content
    assert_equal 4, @user.watches.count
    plan
    get "/account/alerts/#{watches.last.id}"
    assert_includes response.body, "$903", "back when paid again"
  end

  test "free: no history from before the site was added; members get all of it" do
    sign_in
    note(@github, "old-news").update_columns(created_at: 3.days.ago)
    w = @user.watches.create!(site: @github)
    note(@github, "fresh-news")
    pages = [ "/account/alerts", "/account/alerts/#{w.id}" ]
    pages.each { |p| get p; assert_includes response.body, "fresh-news"; assert_not_includes response.body, "old-news", p }
    plan
    pages.each { |p| get p; assert_includes response.body, "old-news" }
  end

  test "free accounts can't add or open more by any address" do
    sign_in
    w = @user.watches.create!(site: @github)
    [ "", "/en", "/ru" ].each do |prefix|
      post "#{prefix}/account/alerts", params: { domain: @fresh.domain, ids: [ 1 ], member: true }, headers: same_origin
      assert_response :unprocessable_content
    end
    assert_equal [ w.id ], @user.watches.ids
    patch "/account/new-paid-sites", params: { digest: "1" }, headers: same_origin
    assert_nil @user.reload.membership
    get "/account/new-paid-sites", params: { limit: 300, member: 1, page: 2 }
    assert_equal 3, response.body.scan('class="pay"').size
    get "/account/compare", params: { ids: [ w.id, w.id ] }
    assert_no_match(/777/, response.body)
  end

  def add(site) = post("/account/alerts", params: { domain: site.domain }, headers: same_origin)
  def remove(site) = delete("/account/alerts/#{@user.watches.find_by!(site: site).id}", headers: same_origin)
  def watched = @user.watches.order(:id).map(&:site)

  test "free: the site can be changed once a week" do
    sign_in
    add @github
    remove @github
    add @github # the same one again is no change
    remove @github
    add @fresh # nor is anything lost by correcting a mistake at once
    assert_equal [ @fresh ], watched
    remove @fresh
    add @fresh
    remove @fresh
    [ @github, @jp[0] ].each { |s| add s; assert_response :unprocessable_content }
    assert_empty watched
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      get "#{prefix}/account/alerts"
      assert_no_match(/translation missing|translation_missing|%\{/i, response.body)
      post "#{prefix}/account/alerts", params: { domain: @github.domain }, headers: same_origin
      assert_no_match(/translation missing|translation_missing|%\{/i, response.body)
    end
    travel 6.days do
      sign_in
      add @github
      assert_response :unprocessable_content
    end
    travel 7.days do
      sign_in
      add @github
      assert_equal [ @github ], watched
      remove @github
      add @jp[0]
      assert_response :unprocessable_content, "and then a week again"
    end
    plan
    [ @jp[0], @jp[1] ].each { |s| add s }
    remove @jp[0]
    add @jp[2]
    assert_equal [ @jp[1], @jp[2] ], watched, "members change as they like"
  end

  test "free: someone already watching before the rule, and an ended plan's list" do
    sign_in
    @user.watches.create!(site: @github)
    remove @github
    add @fresh
    remove @fresh
    add @jp[0]
    assert_response :unprocessable_content
    @user.update!(free_site_id: nil, free_swapped_at: nil)
    @sites.each { |s| @user.watches.create!(site: s) }
    plan(status: "canceled")
    remove @sites[3] # a closed one: always
    remove @sites[0] # opens the second
    assert_equal @sites[1..2], watched
    remove @sites[1]
    assert_response :unprocessable_content
    assert_equal @sites[1..2], watched
    remove @sites[2]
    remove @sites[1] # the last one: always
    assert_empty watched
  end
end
