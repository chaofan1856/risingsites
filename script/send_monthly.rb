# Emails the latest monthly report to every confirmed subscriber. Run it once the month's
# data is imported. Safe to run again: whoever already got this month's issue is skipped.
#   bin/rails runner script/send_monthly.rb              send
#   DRY_RUN=1 bin/rails runner script/send_monthly.rb    only count
#   ONLY=a@b.com bin/rails runner script/send_monthly.rb send to one address (to check it)
$stdout.sync = true
report = MonthlyReport.find(DataMonth.current.strftime("%Y-%m")) or abort "no report for #{DataMonth.current}"
month = report.month.strftime("%Y-%m")
scope = Subscriber.active.where("last_sent_month IS NULL OR last_sent_month < ?", report.month)
scope = Subscriber.active.where(email: ENV["ONLY"].downcase) if ENV["ONLY"]
puts "#{month}: #{scope.count} to send (#{Subscriber.active.count} subscribed)"
exit if ENV["DRY_RUN"]

sent = failed = 0
scope.find_each do |sub|
  SubscriptionMailer.monthly(sub, report).deliver_now
  sub.update_column(:last_sent_month, report.month)
  sent += 1
  sleep 0.1 # stay under the mail provider's rate limit
rescue StandardError => e
  failed += 1
  warn "#{sub.id}: #{e.class}: #{e.message}"
end
puts "#{month}: sent #{sent}, failed #{failed}"
