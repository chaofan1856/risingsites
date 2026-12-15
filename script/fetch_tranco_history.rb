# Downloads past Tranco top-1M lists, one per month, as storage/tranco/YYYY-MM.csv: the
# list published on the 1st of the following month (the same rule fetch_tranco.rb follows).
# Months already there are skipped. Then run script/import_tranco.rb to load them.
#   FROM=2024-06 bin/rails runner script/fetch_tranco_history.rb
#   FROM=2024-06 TO=2025-05 bin/rails runner script/fetch_tranco_history.rb
require "net/http"
require "json"

from = Date.strptime(ENV.fetch("FROM"), "%Y-%m")
to = ENV["TO"] ? Date.strptime(ENV["TO"], "%Y-%m") : Date.current.prev_month.beginning_of_month
dir = Rails.root.join(ENV.fetch("TRANCO_DIR", "storage/tranco"))
FileUtils.mkdir_p(dir)
$stdout.sync = true

get = lambda do |uri, read_timeout: 30|
  Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 20, read_timeout: read_timeout) do |http|
    res = http.request_get(uri.request_uri, "User-Agent" => "RisingSites data import")
    res = http.request_get(URI(res["location"]).request_uri) if res.is_a?(Net::HTTPRedirection) && URI(res["location"]).host == uri.host
    raise "#{uri} → #{res.code}" unless res.is_a?(Net::HTTPSuccess)
    res.body
  end
end

month = from
while month <= to
  target = dir.join("#{month.strftime("%Y-%m")}.csv")
  if target.exist? && target.size > 1_000_000
    month = month.next_month
    next
  end
  date = month.next_month.iso8601
  begin
    id = JSON.parse(get.(URI("https://tranco-list.eu/api/lists/date/#{date}")))["list_id"] or raise "no list for #{date}"
    csv = get.(URI("https://tranco-list.eu/download/#{id}/1000000"), read_timeout: 300)
    lines = csv.count("\n")
    raise "unexpected list #{id}: #{lines} lines" unless lines > 900_000 && csv.start_with?("1,")
    File.write("#{target}.part", csv)
    File.rename("#{target}.part", target)
    puts "#{target.basename}: list #{id} of #{date} (#{lines} sites)"
  rescue StandardError => e
    puts "#{month.strftime("%Y-%m")}: failed (#{e.message}), skipped"
  end
  sleep 2 # be gentle with a free service
  month = month.next_month
end
