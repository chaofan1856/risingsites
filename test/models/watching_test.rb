require "test_helper"

class WatchingTest < ActiveSupport::TestCase
  Crawl = Struct.new(:call, :html)
  PAGE = (1..60).map { |i| "<div class=\"box-#{("a".."zz").to_a[i]} row\">x</div>" }.join.freeze
  NEW_PAGE = (1..60).map { |i| "<section class=\"panel-#{("a".."zz").to_a[i]} grid\">x</section>" }.join.freeze

  setup do
    build_world
    ActionMailer::Base.deliveries.clear
  end

  def result(status = :ok, name: "GitHub", description: "Build software", providers: [], html: PAGE)
    Crawl.new(HomepageCrawl::Result.new(status: status, name: name, description: description, providers: providers), html)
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
    WatchRunner.new(watcher: watcher).call
    assert_equal 2, looked.size, "not due again yet"
    assert_equal 1, ActionMailer::Base.deliveries.size
  end
end
