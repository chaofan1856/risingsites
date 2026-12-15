# Emails the latest monthly report to every confirmed subscriber (also: 后台 → 订阅用户 → 发送本月月报).
# Run it once the month's data is imported. Safe to run again.
#   bin/rails runner script/send_monthly.rb              send
#   DRY_RUN=1 bin/rails runner script/send_monthly.rb    only count
#   ONLY=a@b.com bin/rails runner script/send_monthly.rb send to one address (to check it)
$stdout.sync = true
send = MonthlySend.new
puts "#{send.month}: #{send.pending.count} to send (#{Subscriber.active.count} subscribed)"
exit if ENV["DRY_RUN"]
sent, failed = send.deliver(only: ENV["ONLY"], log: ->(m) { warn m })
puts "#{send.month}: sent #{sent}, failed #{failed}"
