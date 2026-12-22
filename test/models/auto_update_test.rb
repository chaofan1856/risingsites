require "test_helper"

class AutoUpdateTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    build_world # data up to 2026-11
    @lists = Dir.mktmpdir
    Setting.update_all_from({ "updates.lists_on" => false })
    write("2026-12-14", "github.com" => 30, "jp1.example.jp" => 9_000, "jp2.example.jp" => 5_000, "jp4.example.jp" => 20_000, "adult.example" => 90_000, "hidden.example" => 90_000)
    write("2026-12-21", "github.com" => 30, "jp1.example.jp" => 6_000, "jp2.example.jp" => 8_000, "jp4.example.jp" => 9_500, "adult.example" => 2_000, "hidden.example" => 2_000, "brand-new.example" => 40_000)
  end
  teardown { FileUtils.remove_entry(@lists) }

  def write(day, ranks) = File.write("#{@lists}/#{day}.csv", ranks.map { |d, r| "#{r},#{d}\r\n" }.join)
  def source = ->(date) { "#{@lists}/#{date.iso8601}.csv" }
  def at(time, &) = travel_to(Time.utc(*time), &)

  test "the weekly report compares two lists and shows only listed sites" do
    report = WeeklyReportBuilder.new(Date.new(2026, 12, 21), source: source).call
    assert_equal %w[jp4.example.jp jp1.example.jp], report.risers.map { |e| e.site.domain }
    assert_equal %w[jp2.example.jp], report.fallers.map { |e| e.site.domain }
    assert_equal %w[jp4.example.jp], report.entered.map { |e| e.site.domain }
    assert WeeklyReport.made?(Date.new(2026, 12, 21))
    assert_equal({ sites: 7, newcomers: 1, up: 4, down: 1 }, report.stats)
    @jp[3].update!(hidden: true)
    assert_equal %w[jp1.example.jp], WeeklyReport.find(report.id).risers.map { |e| e.site.domain }
    assert_no_difference("WeeklyReport.count") { WeeklyReportBuilder.new(Date.new(2026, 12, 21), source: source).call }
  end

  test "the weekly report leaves out junk, twins and sites from beyond the top 100,000" do
    good = "A plain description of what this site does."
    { "junk.example" => "优质的豆腐，香气四溢，让人食欲大增。结合自身实际情况，选择最适合自己的方案。总体来看不错，制作简单。",
      "blackfaggot.example" => "some text that is long enough", "short.example" => "Home", "mulewosizeseha.com" => good,
      "stuffed.example" => ([ "签证多少钱" ] * 5 + %w[签证多代办 签证多办理 签证多价格 签证多材料]).join(","),
      "far.example" => good, "twin.io" => good, "twin.ru" => good }.each do |domain, text|
      make_site(domain, name: "Some Name", category: "dev", base_rank: 50_000).update!(description: text)
    end
    names = %w[junk.example blackfaggot.example short.example mulewosizeseha.com stuffed.example twin.io twin.ru]
    write("2026-12-14", names.to_h { |d| [ d, 60_000 ] }.merge("far.example" => 400_000))
    write("2026-12-21", names.to_h { |d| [ d, 20_000 ] }.merge("far.example" => 20_001, "twin.ru" => 30_000))
    build = -> { WeeklyReportBuilder.new(Date.new(2026, 12, 21), source: source).call.risers.map { |e| e.site.domain } }
    assert_equal %w[twin.io], build.call
    Site.find_by(domain: "short.example").update!(board_approved: true)
    assert_equal %w[short.example twin.io], build.call.sort
  end

  test "an issue made with older rules is made again" do
    WeeklyReport.create!(week: "2026-12-21", prev_week: "2026-12-14", data: { stats: {} })
    UpdateRun.create!(kind: "weekly", period: "2026-12-21", status: "done", started_at: 1.hour.ago)
    at([ 2026, 12, 22, 7 ]) { assert_equal "weekly", AutoUpdate.claim }
  end

  test "free rankings: saved once a week, and a failed list is fetched again on its own" do
    Setting.update_all_from({ "updates.weekly_on" => false, "updates.monthly_on" => false, "updates.lists_on" => true })
    dir = Dir.mktmpdir
    ENV["FREE_LISTS_DIR"] = dir
    calls = []
    broken = true
    fetch = lambda do |url, path|
      calls << url
      case url
      when /majestic/ then File.write(path, "GlobalRank,TldRank,Domain,TLD\n1,1,google.com,com\n2,2,facebook.com,com\n")
      when /umbrella/
        raise FreeLists::Error, "对方返回 503" if broken
        Dir.mktmpdir { |d| File.write("#{d}/top-1m.csv", "1,com\r\n2,google.com\r\n"); system("zip", "-qj", "#{d}/a.zip", "#{d}/top-1m.csv", exception: true); FileUtils.cp("#{d}/a.zip", path) }
      else return_missing = :missing
      end
      return_missing
    end
    at([ 2026, 12, 22, 1 ]) do
      assert_equal "lists", AutoUpdate.claim
      assert_raises(AutoUpdate::Error) { AutoUpdate.lists!(fetch: fetch) }
      AutoUpdate.finish("lists", false)
      assert_match(/majestic.*503/, UpdateRun.last.message)
      assert_nil AutoUpdate.claim
    end
    broken = false
    calls.clear
    at([ 2026, 12, 22, 8 ]) do
      assert_equal "lists", AutoUpdate.claim
      AutoUpdate.lists!(fetch: fetch)
      AutoUpdate.finish("lists", true)
      assert_nil AutoUpdate.claim
      assert_equal Date.new(2026, 12, 28), AutoUpdate.next_on("lists")
    end
    assert_empty calls.grep(/majestic/)
    assert_equal %w[majestic-2026-12-21.csv.gz umbrella-2026-12-21.csv.gz], Dir.children(dir).sort
    assert_equal "1,google.com\n2,facebook.com\n", Zlib.gunzip(File.binread("#{dir}/majestic-2026-12-21.csv.gz"))
    assert_equal "1,com\n2,google.com\n", Zlib.gunzip(File.binread("#{dir}/umbrella-2026-12-21.csv.gz"))
  ensure
    ENV.delete("FREE_LISTS_DIR")
    FileUtils.remove_entry(dir) if dir
  end

  test "a new weekday doesn't bring an older issue; the newest is the one made again" do
    Setting.update_all_from({ "updates.monthly_on" => false, "updates.weekly_day" => "5" })
    issue = WeeklyReport.create!(week: "2026-12-21", prev_week: "2026-12-14", data: { rules: WeeklyReport::RULES })
    at([ 2026, 12, 22, 4 ]) do
      assert_nil AutoUpdate.claim
      assert_equal Date.new(2026, 12, 25), AutoUpdate.next_on("weekly")
      issue.update!(data: { rules: 1 })
      assert_equal "weekly", AutoUpdate.claim
      assert_equal issue.week, UpdateRun.last.period
      issue.update!(data: { rules: WeeklyReport::RULES })
      AutoUpdate.finish("weekly", true)
    end
    at([ 2026, 12, 25, 1 ]) { assert_equal Date.new(2026, 12, 24), AutoUpdate.period("weekly") }
  end

  test "a run cut off by a deploy starts again at once, but not for ever" do
    Setting.update_all_from({ "updates.monthly_on" => false })
    at([ 2026, 12, 22, 1 ]) do
      3.times { assert_equal "weekly", AutoUpdate.claim }
      assert_nil AutoUpdate.claim
      assert_equal 3, UpdateRun.where(status: "failed").count
    end
    at([ 2026, 12, 22, 8 ]) { assert_equal "weekly", AutoUpdate.claim }
  end

  test "weekly: due from the chosen weekday, once, and again 6 hours after a failure" do
    at([ 2026, 12, 21, 12 ]) { assert_equal Date.new(2026, 12, 14), AutoUpdate.period("weekly") } # Monday: still last week's
    at([ 2026, 12, 22, 0, 5 ]) do
      assert_equal "weekly", AutoUpdate.claim
      assert_equal Date.new(2026, 12, 21), UpdateRun.current("weekly").period
      AutoUpdate.finish("weekly", false)
      assert_nil AutoUpdate.claim
    end
    at([ 2026, 12, 22, 7 ]) do
      assert_equal "weekly", AutoUpdate.claim
      AutoUpdate.weekly!(source: source)
      AutoUpdate.finish("weekly", true)
      assert_nil AutoUpdate.claim
      assert_equal Date.new(2026, 12, 29), AutoUpdate.next_on("weekly")
    end
  end

  test "monthly: due from the chosen day until the data is in" do
    Setting.update_all_from({ "updates.weekly_on" => false, "updates.monthly_day" => "5" })
    at([ 2026, 12, 22 ]) { assert_nil AutoUpdate.claim; assert_equal Date.new(2027, 1, 5), AutoUpdate.next_on("monthly") }
    at([ 2027, 1, 4 ]) { assert_nil AutoUpdate.claim }
    at([ 2027, 1, 5 ]) do
      assert_equal "monthly", AutoUpdate.claim
      assert_equal Date.new(2026, 12, 1), UpdateRun.current("monthly").period
      AutoUpdate.finish("monthly", true)
      assert_nil AutoUpdate.claim
    end
    Setting.update_all_from({ "updates.monthly_on" => false })
    at([ 2027, 2, 6 ]) { assert_nil AutoUpdate.claim; assert_nil AutoUpdate.next_on("monthly") }
  end

  test "a run cut off by a restart is closed and doesn't block the next one" do
    UpdateRun.create!(kind: "weekly", period: Date.new(2026, 12, 14), status: "running", started_at: 1.day.ago)
    at([ 2026, 12, 22 ]) { assert_equal "weekly", AutoUpdate.claim }
    assert_equal %w[failed running], UpdateRun.order(:id).pluck(:status)
  end

  test "after the monthly import nothing is published, posted or emailed unless switched on" do
    Subscriber.create!(email: "reader@example.com", locale: "en", confirmed_at: Time.current)
    assert_no_emails { AutoUpdate.after_monthly! }
    drafts = Article.where(slug: MonthlyArticleDraft.slug(DataMonth.current))
    assert_equal 6, drafts.count
    assert_equal 0, drafts.published.count
    assert_equal 0, SocialPost.count

    drafts.where(locale: "en").destroy_all
    Setting.update_all_from({ "updates.monthly_publish" => true, "updates.monthly_email" => true })
    assert_emails(1) { AutoUpdate.after_monthly! }
    assert_equal %w[en], drafts.published.pluck(:locale) # the others were already there
    assert_no_emails { AutoUpdate.after_monthly! }
  end

  test "the weekly post fits on X in every language" do
    report = WeeklyReportBuilder.new(Date.new(2026, 12, 21), source: source).call
    Setting::LOCALES.each do |l|
      social = WeeklySocial.new(report, locale: l)
      assert_operator MonthlySocial.x_length(social.x_text), :<=, 280
      assert_includes social.telegram_text, "/weekly/2026-12-21"
    end
  end
end
