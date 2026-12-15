# Posts this month's report to the site's Telegram channel and X account (also: 后台 → 社交推送).
# Channels that aren't set up, or already have this month's post, are skipped.
#   bin/rails runner script/post_social.rb
#   DRY_RUN=1 bin/rails runner script/post_social.rb    only print the posts
$stdout.sync = true
social = MonthlySocial.new
failed = false
SocialPost::CHANNELS.each do |channel|
  if ENV["DRY_RUN"]
    puts "== #{channel} (#{MonthlySocial.x_length(social.text_for(channel))} as X counts)\n#{social.text_for(channel)}\n\n"
  elsif !MonthlySocial.ready?(channel)
    puts "#{channel}: not set up, skipped"
  elsif social.posted?(channel)
    puts "#{channel}: #{social.report.to_param} already posted"
  else
    post = social.post(channel)
    puts "#{channel}: #{post.status} #{post.url || post.error}"
    failed ||= post.status == "failed"
  end
end
exit 1 if failed
