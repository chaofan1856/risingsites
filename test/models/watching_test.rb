require "test_helper"

class WatchingTest < ActiveSupport::TestCase
  Crawl = Struct.new(:call, :html, :pages) do
    def address = "https://github.com/"
    def robots = "User-agent: GPTBot\nDisallow: /\n\nSitemap: https://github.com/sitemap.xml"
    def closed_to?(agent) = agent == "gptbot"
    def read(url) = pages.to_h[url]
  end
  PAGE = (1..60).map { |i| "<div class=\"box-#{("a".."zz").to_a[i]} row\">x</div>" }.join.freeze
  NEW_PAGE = (1..60).map { |i| "<section class=\"panel-#{("a".."zz").to_a[i]} grid\">x</section>" }.join.freeze

  setup do
    build_world
    ActionMailer::Base.deliveries.clear
  end

  def result(status = :ok, name: "GitHub", description: "Build software", providers: [], html: PAGE, pages: nil)
    Crawl.new(HomepageCrawl::Result.new(status: status, name: name, description: description, providers: providers), html, pages)
  end

  def look(...) = SiteWatcher.new(@github, crawl: ->(_) { result(...) }).call.map(&:kind)
  def check = SiteCheck.find_by!(site: @github)

  test "the first look only remembers; a change counts when seen twice in a row" do
    assert_empty look
    assert_empty look(name: "GitHub!")
    assert check.due?(1.hour.from_now), "looked at again soon, to be sure"
    assert_empty look, "back to the old name: a one-off"
    assert_not check.due?(1.hour.from_now)
    assert_empty look(name: "GitHub!", providers: [ "Stripe" ])
    assert_equal %w[title payment], look(name: "GitHub!", providers: [ "Stripe" ])
    assert_equal({ "from" => "GitHub", "to" => "GitHub!" }, SiteChange.find_by(kind: "title").details)
    assert_equal({ "added" => [ "Stripe" ], "removed" => [] }, SiteChange.find_by(kind: "payment").details)
    assert_empty look(name: "GitHub!", providers: [ "Stripe" ])
  end

  test "a page that differs every time stays quiet, and isn't asked for hourly" do
    look
    5.times { |i| assert_empty look(name: "Slogan #{i}") }
    assert_not check.due?(1.hour.from_now)
  end

  test "a new design is noticed, small edits aren't" do
    look
    2.times { assert_empty look(html: PAGE + '<p class="extra">x</p>') }
    assert_empty look(html: NEW_PAGE)
    assert_equal [ "layout" ], look(html: NEW_PAGE)
    2.times { assert_empty look(html: "<p>short</p>"), "too little to tell" }
  end

  test "prices: a change counts, a page that shows none says nothing" do
    home = PAGE + '<a href="/pricing?x=1">Pricing</a>'
    at = ->(body) { look(html: home, pages: { "https://github.com/pricing" => body }) }
    assert_empty at.("<b>$9</b>/mo and <span>$</span><span>29</span>, 1.299,00 €")
    assert_equal [ "$29", "$9", "1.299,00€" ], check.seen["prices"]
    3.times { assert_empty at.("<div id=app></div>") }
    assert_empty at.("$12 $29 1.299,00 €")
    assert_equal [ "prices" ], at.("$12 $29 1.299,00 €")
    assert_equal({ "added" => [ "$12" ], "removed" => [ "$9" ], "url" => "https://github.com/pricing" }, SiteChange.last.details)
  end

  test "the pricing page is found on the site's links" do
    link = ->(html) { PricePage.link(html, "https://a.com/") }
    assert_equal "https://a.com/pricing", link.('<a href="/blog/our-new-prices-explained-at-length">x</a><a class="n" href="/pricing#top">Plans</a>')
    assert_equal "https://a.com/en/plans/", link.('<a href="https://a.com/en/plans/">See</a>')
    assert_nil link.('<a href="/about">About</a><a href="mailto:x@a.com">Mail</a>')
    assert_nil link.("")
  end

  test "robots.txt decides which other pages are read" do
    crawl = HomepageCrawl.new("a.com")
    crawl.instance_variable_set(:@robots, "User-agent: *\nDisallow: /private\nDisallow: /*.php$\nAllow: /private/ok")
    { "/pricing" => true, "/private/x" => false, "/private/ok" => true, "/a.php" => false, "/a.php5" => true }.each { |path, ok| assert_equal ok, crawl.send(:path_allowed?, path), path }
    assert_not crawl.closed_to?("gptbot")
  end

  test "health check" do
    html = '<html lang="zh"><head><title>飞网网站排行榜</title><meta name="Viewport" content="width=device-width"><meta name="robots" content="noindex"></head><body><h1>A</h1><h1>B</h1></body></html>'
    a = SiteAudit.new(Crawl.new(nil, html)).call
    assert_equal SiteAudit::CHECKS, a.keys
    assert_equal %w[title mobile lang https sitemap], a.select { |_, v| v }.keys
    assert_nil a["image_alt"]
    assert_equal 42, SiteAudit.score(a)
    assert_nil SiteAudit.score({})
    SiteAudit.new(Crawl.new(nil, nil)).call
  end

  test "newly paid sites: free first, then paid twice in a row; weekly email to members" do
    Dir.mktmpdir do |dir|
      ENV["FREE_LISTS_DIR"] = dir
      Zlib::GzipWriter.open("#{dir}/majestic-2026-12-21.csv.gz") { |z| z.puts "1,github.com", "2,fresh-tool.ai", "3,unknown.example" }
      paid = { "github.com" => [ "Stripe" ], "fresh-tool.ai" => [] }
      run = -> { PaymentRadar.new(crawl: ->(d) { HomepageCrawl::Result.new(status: :ok, providers: paid[d]) }).call }
      assert_equal 2, run.call
      assert_equal 0, run.call, "seen already this week"
      paid["fresh-tool.ai"] = [ "Paddle" ]
      travel 7.days
      run.call
      assert_equal 0, PaidStart.count, "once isn't enough"
      travel 1.hour
      assert_equal 1, run.call
      assert_equal [ [ @fresh.id, [ "Paddle" ] ] ], PaidStart.pluck(:site_id, :providers), "github was paid from the start"
    ensure
      ENV.delete("FREE_LISTS_DIR")
    end
    Setting.update_all_from({ "mail.resend_api_key" => "re_x" })
    ActionMailer::Base.delivery_method = :test
    %w[a b c].each_with_index { |n, i| Membership.create!(user: User.create!(email: "#{n}@example.com", password: "correct horse", locale: %w[zh ru en][i]), status: "active", paid_until: 60.days.from_now, digest: i < 2) }
    WatchRunner.new.call
    travel 7.days
    2.times { WatchRunner.new.call }
    assert_equal %w[a@example.com b@example.com], ActionMailer::Base.deliveries.flat_map(&:to).sort
    assert_includes ActionMailer::Base.deliveries.first.html_part.decoded, "fresh-tool.ai"
  end

  test "free accounts: only their first site is looked at, while the plan is for sale" do
    u = User.create!(email: "f@example.com", password: "correct horse", locale: "en")
    [ @github, @fresh ].each { |s| u.watches.create!(site: s) }
    assert_empty WatchRunner.active_watches
    Setting.update_all_from({ "billing.on" => true, "billing.stripe_secret_key" => "sk_test_a", "billing.stripe_webhook_secret" => "whsec_1", "billing.portal_id" => "bpc_1", "mail.resend_api_key" => "re_x" })
    assert_equal [ @github.id ], WatchRunner.active_watches.pluck(:site_id)
  end

  test "down after three failures, then back" do
    look
    2.times { assert_empty look(:unreachable) }
    assert_equal [ "down" ], look(:unreachable)
    assert_empty look(:unreachable)
    assert_equal [ "up" ], look
    look(:unreachable)
    assert_empty look(:blocked), "one failure isn't down"
  end

  test "a site inside our own network is not read" do
    crawl = HomepageCrawl.new("localhost", public_only: true)
    assert_equal :unreachable, crawl.call.status
    %w[127.0.0.1 10.0.0.5 169.254.169.254 ::1].each { |ip| assert_not crawl.send(:public_host?, ip), ip }
    assert crawl.send(:public_host?, "8.8.8.8")
  end

  test "one email per member with everything new; nothing for people whose plan ended" do
    Setting.update_all_from({ "mail.resend_api_key" => "re_x" })
    ActionMailer::Base.delivery_method = :test
    users = %w[a b].map { |n| User.create!(email: "#{n}@example.com", password: "correct horse", locale: "en") }
    Membership.create!(user: users[0], status: "active", paid_until: 5.days.from_now)
    Membership.create!(user: users[1], status: "active", paid_until: 5.days.ago)
    SiteChange.create!(site: @github, kind: "down")
    users.each { |u| u.watches.create!(site: @github); u.watches.create!(site: @fresh) }
    looked = []
    watcher = lambda do |site|
      looked << site.domain
      SiteChange.create!(site: site, kind: "title", details: { from: "Old", to: "<b>New</b>" })
      SiteCheck.create_or_find_by!(site: site).update!(checked_at: Time.current, status: "ok")
    end
    WatchRunner.new(watcher: watcher).call
    assert_equal %w[fresh-tool.ai github.com], looked.sort
    mail = ActionMailer::Base.deliveries.sole
    assert_equal [ "a@example.com" ], mail.to
    assert_equal "2 sites you watch have changed", mail.subject
    html = mail.html_part.decoded
    assert_includes html, "&lt;b&gt;New"
    assert_not_includes html, "Down:", "from before the site was added"
    assert_match %r{/en/alerts/stop/}, mail["List-Unsubscribe"].value
    users[0].update!(alert_emails: false)
    SiteChange.create!(site: @github, kind: "layout")
    WatchRunner.new(watcher: watcher).call
    assert_equal 2, looked.size, "not due again yet"
    assert_equal 1, ActionMailer::Base.deliveries.size
  end
end
