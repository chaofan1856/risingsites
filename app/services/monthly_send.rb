# Emails the latest monthly report to every confirmed subscriber. Safe to run again: whoever
# already got this month's issue is skipped. Used by script/send_monthly.rb and the admin.
class MonthlySend
  Error = Class.new(StandardError)

  attr_reader :report

  def initialize
    @report = MonthlyReport.find(DataMonth.current.strftime("%Y-%m")) or raise Error, "no report for #{DataMonth.current}"
  end

  def month = report.month.strftime("%Y-%m")
  def pending = Subscriber.active.where("last_sent_month IS NULL OR last_sent_month < ?", report.month)
  def sent_count = Subscriber.active.where(last_sent_month: report.month).count

  # Returns [sent, failed]. only: one address, to check the email before sending to everyone.
  def deliver(only: nil, log: nil)
    scope = only ? Subscriber.active.where(email: only.to_s.strip.downcase) : pending
    sent = failed = 0
    scope.find_each do |sub|
      SubscriptionMailer.monthly(sub, report).deliver_now
      sub.update_column(:last_sent_month, report.month) unless only
      sent += 1
      sleep 0.1 # stay under the mail provider's rate limit
    rescue StandardError => e
      failed += 1
      log&.call("#{sub.id}: #{e.class}: #{e.message}")
    end
    Rails.cache.write("monthly-send-last", { "month" => month, "sent" => sent, "failed" => failed, "at" => Time.current.iso8601 }) unless only
    [ sent, failed ]
  end
end
