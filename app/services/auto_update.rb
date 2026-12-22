# The automatic monthly and weekly updates, as set in 后台 → 自动更新. bin/scheduler asks
# `claim` what to do now, runs it, and reports back with `finish`. The console can ask for a
# run at any time (`request!`).
#   monthly  bin/monthly, for the month that just ended, from the chosen day of the month (UTC)
#   weekly   weekly!, for the list of the day before the chosen weekday (UTC)
#   lists    lists!, once a week (from Monday, UTC): keeps the free rankings (FreeLists)
# Emailing subscribers and posting to Telegram/X happen only when switched on.
module AutoUpdate
  Error = Class.new(StandardError)
  RETRY_AFTER = 6.hours
  CUT_OFF = "运行被中断".freeze # by a deploy or a restart, not by a problem
  MAX_CUT_OFF = 3
  DAYS = (1..28)
  WEEKDAYS = (1..7) # Monday is 1

  module_function

  def on?(kind) = Setting.get("updates.#{kind}_on")
  def today = Time.now.utc.to_date
  def monthly_day = Setting.get("updates.monthly_day").to_i.clamp(DAYS.min, DAYS.max)
  def weekly_day = Setting.get("updates.weekly_day").to_i.clamp(WEEKDAYS.min, WEEKDAYS.max)

  # What the newest due issue covers: the first day of last month, the day of the weekly list,
  # or this week's Monday.
  def period(kind)
    return today.beginning_of_month.prev_month if kind == "monthly"
    return today.beginning_of_week if kind == "lists"
    # Never one older than the newest issue: after a change of weekday the last due day can lie
    # before it, and the newest is the one to keep up to date.
    [ today - ((today.cwday - weekly_day) % 7) - 1, WeeklyReport.maximum(:week) ].compact.max
  end

  # The kind to run now, marked as running; nil when there is nothing to do.
  def claim
    # The scheduler does one thing at a time, so a run still open here was cut off (a deploy, a restart).
    UpdateRun.where(status: "running").find_each { |r| r.note(CUT_OFF); r.update!(status: "failed", finished_at: Time.current) }
    run = UpdateRun.where(status: "requested").order(:id).first
    unless run
      kind = UpdateRun::KINDS.find { |k| due?(k) } or return
      run = UpdateRun.new(kind: kind, period: period(kind))
    end
    run.update!(status: "running", started_at: Time.current)
    run.kind
  end

  def due?(kind)
    return false unless on?(kind)
    runs = UpdateRun.where(kind: kind, period: period(kind))
    failed = runs.where(status: "failed")
    # A run that was cut off starts again at once, unless that keeps happening.
    recent = failed.where(started_at: RETRY_AFTER.ago..).pluck(:message)
    cut_off = recent.count { |m| m.to_s.include?(CUT_OFF) }
    return false if cut_off < recent.size || cut_off >= MAX_CUT_OFF
    return !WeeklyReport.made?(period(kind)) if kind == "weekly"
    return false if runs.exists?(status: "done")
    return true if kind == "lists"
    today.day >= monthly_day && (DataMonth.current < period(kind) || failed.exists?)
  end

  # The day the next issue is made on, for the console.
  def next_on(kind)
    return unless on?(kind)
    return today if due?(kind)
    return today + ((weekly_day - today.cwday - 1) % 7) + 1 if kind == "weekly"
    return today.beginning_of_week + 7 if kind == "lists"
    day = today.change(day: monthly_day)
    day > today ? day : day.next_month
  end

  def finish(kind, ok)
    run = UpdateRun.current(kind) or return
    run.update!(status: ok ? "done" : "failed", finished_at: Time.current)
    # bin/monthly sends its own alert, naming the step.
    return if ok || kind == "monthly" || UpdateRun.where(kind: kind, period: run.period, status: "failed").where.not(id: run.id).exists?
    name = kind == "lists" ? "免费榜单保存" : "周报更新"
    AdminMailer.alert("#{name}失败", "#{run.period} 这一期没有完成：#{run.message.presence || "原因见服务器上的 storage/logs/#{kind}.log"}\n6 小时后会自动重试。").deliver_now
  end

  # From the console: run now, or as soon as the current run is over.
  def request!(kind)
    raise Error, "未知的更新类型" unless kind.in?(UpdateRun::KINDS)
    raise Error, "已经在运行或排队了" if UpdateRun.open.exists?(kind: kind)
    run = UpdateRun.create!(kind: kind, period: period(kind), status: "requested", manual: true)
    FileUtils.mkdir_p(flag.dirname)
    FileUtils.touch(flag)
    run
  end

  # bin/scheduler looks for this file every few seconds (web and scheduler share storage/).
  def flag = Rails.root.join(ENV.fetch("SCHEDULER_STATE", "storage/scheduler"), "update.requested")

  # The weekly report, start to finish. Making the same week again replaces it.
  def weekly!(source: TrancoList.method(:path_for))
    run = UpdateRun.current("weekly")
    week = run&.period || period("weekly")
    report = WeeklyReportBuilder.new(week, source: source).call
    TrancoList.prune(before: week)
    StatsCache.drop_pages
    note(run, post(WeeklySocial.new(report))) if Setting.get("updates.weekly_social")
    report
  rescue StandardError => e
    note(run, e.message)
    raise
  end

  # Keeps this week's free rankings. What was saved stays; the next try fetches only the rest.
  def lists!(fetch: FreeLists.method(:download))
    run = UpdateRun.current("lists")
    saved, problems = FreeLists.save!(run&.period || period("lists"), fetch: fetch)
    note(run, "已保存 #{saved.join("、")}") if saved.any?
    return if problems.empty?
    note(run, problems.join("；"))
    raise Error, problems.join("；")
  end

  # Last step of bin/monthly, once the new month is in. The data is already live by now, so a
  # problem here is noted and emailed; it doesn't make the whole update run again.
  def after_monthly!
    run = UpdateRun.current("monthly")
    problems = []
    steps = { "月报文章" => -> { publish_article }, "社交推送" => -> { post(MonthlySocial.new) if monthly?("social", "SOCIAL") },
              "月报邮件" => -> { email if monthly?("email", "SEND") } }
    steps.each do |name, step|
      note(run, step.call)
    rescue StandardError => e
      problems << "#{name}：#{e.message}"
    end
    return if problems.empty?
    note(run, problems.join("；"))
    AdminMailer.alert("月报已更新，但有一步没完成", problems.join("\n")).deliver_now
  end

  def monthly_failed(step) = note(UpdateRun.current("monthly"), "这一步出错了：#{step}")

  # A switch in the console, or SOCIAL=1 / SEND=1 when bin/monthly is run by hand.
  def monthly?(name, env) = Setting.get("updates.monthly_#{name}") || ENV[env] == "1"

  # Publishes only the drafts written now: ones that were already there are an editor's.
  def publish_article
    draft = MonthlyArticleDraft.new
    made = draft.create!
    return if made.empty?
    return "文章草稿已写好" unless Setting.get("updates.monthly_publish")
    Article.where(slug: draft.slug, locale: made).find_each { |a| a.update!(published_at: Time.current) }
    StatsCache.drop_pages
    "文章已发布"
  end

  def email
    raise Error, "Resend 还没有设置好，没有发送" if Rails.env.production? && !Setting.mail_ready?
    sent, failed = MonthlySend.new.deliver(log: ->(m) { warn m })
    raise Error, "成功 #{sent} 封，失败 #{failed} 封" if failed.positive?
    "邮件已发送 #{sent} 封"
  end

  # Channels that aren't set up, or already have this issue, are skipped.
  def post(social)
    names = { "telegram" => "Telegram", "x" => "X" }
    names.filter_map do |channel, name|
      next if social.posted?(channel)
      next "#{name} 未设置，跳过" unless MonthlySocial.ready?(channel)
      post = social.post(channel)
      post.status == "sent" ? "已发到 #{name}" : "#{name} 发布失败（#{post.error}）"
    end.join("；")
  end

  def note(run, text) = (run.note(text) if run && text.present?)
end
