require "test_helper"

class AutoUpdateTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    build_world # data up to 2026-11
    @lists = Dir.mktmpdir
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
    assert_equal({ sites: 7, newcomers: 1, up: 4, down: 1 }, report.stats)
    @jp[3].update!(hidden: true)
    assert_equal %w[jp1.example.jp], WeeklyReport.find(report.id).risers.map { |e| e.site.domain }
    assert_no_difference("WeeklyReport.count") { WeeklyReportBuilder.new(Date.new(2026, 12, 21), source: source).call }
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
