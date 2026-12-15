# Owner claims and the notes owners left about their figures, newest first.
#   bin/rails runner script/owner_feedback.rb [days]   (default 30)
days = (ARGV.first || 30).to_i
since = days.days.ago
claims = SiteClaim.includes(:site).where("updated_at >= ?", since)
puts "Last #{days} days: #{claims.count} claims started, #{claims.where.not(verified_at: nil).count} verified, " \
     "#{Site.where("claimed_at >= ?", since).count} profiles edited"
SiteClaim.includes(:site).where("feedback_at >= ?", since).order(feedback_at: :desc).each do |c|
  s = c.site
  puts "\n#{c.feedback_at.strftime("%Y-%m-%d")}  #{s.domain}  (rank #{s.latest_rank || "—"}, est. #{s.latest_visits || "—"}/month, verified by #{c.verified_by})"
  puts c.feedback.gsub(/^/, "  ")
end
