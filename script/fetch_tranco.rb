# Downloads the latest Tranco top-1M list as storage/tranco/YYYY-MM.csv, where YYYY-MM is
# the month that just ended (the month the new data describes). Skips if the file exists.
#   bin/rails runner script/fetch_tranco.rb
#   MONTH=2026-12 bin/rails runner script/fetch_tranco.rb
require "net/http"
require "open3"

month = ENV["MONTH"] || Date.current.prev_month.strftime("%Y-%m")
dir = Rails.root.join(ENV.fetch("TRANCO_DIR", "storage/tranco"))
FileUtils.mkdir_p(dir)
target = dir.join("#{month}.csv")
if target.exist? && target.size > 1_000_000
  puts "#{target.basename} already there"
  exit
end

url = URI(ENV.fetch("TRANCO_URL", "https://tranco-list.eu/top-1m.csv.zip"))
zip = dir.join(".download.zip")
puts "downloading #{url}"
Net::HTTP.start(url.host, url.port, use_ssl: true, open_timeout: 20, read_timeout: 300) do |http|
  res = http.request_get(url.request_uri)
  res = http.request_get(URI(res["location"]).request_uri) if res.is_a?(Net::HTTPRedirection) && URI(res["location"]).host == url.host
  abort "Tranco download failed: #{res.code}" unless res.is_a?(Net::HTTPSuccess)
  File.binwrite(zip, res.body)
end
csv, err, status = Open3.capture3("unzip", "-p", zip.to_s)
abort "unzip failed: #{err}" unless status.success?
lines = csv.count("\n")
abort "unexpected list: #{lines} lines" unless lines > 900_000 && csv.start_with?("1,")
File.write("#{target}.part", csv)
File.rename("#{target}.part", target)
File.delete(zip)
puts "saved #{target.basename} (#{lines} sites)"
