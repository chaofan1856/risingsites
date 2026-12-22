require "net/http"
require "json"

# The Tranco top-1M list of one day, kept as storage/tranco-weekly/YYYY-MM-DD.csv (apart from
# the monthly files, which import_tranco.rb reads as months). A day's list appears in the
# evening (UTC).
module TrancoList
  Error = Class.new(StandardError)
  HOST = "https://tranco-list.eu".freeze
  MIN_LINES = 900_000
  PAUSE = 2        # seconds before every request: the service is free and answers 429 to fast ones
  BUSY_WAIT = 30   # seconds to wait after a 429, a few times

  module_function

  def dir = Rails.root.join(ENV.fetch("TRANCO_WEEKLY_DIR", "storage/tranco-weekly"))

  def path_for(date)
    path = dir.join("#{date.iso8601}.csv")
    return path if path.exist?
    id = JSON.parse(get("#{HOST}/api/lists/date/#{date.iso8601}"))["list_id"].to_s
    raise Error, "#{date} 的榜单还没有发布" unless id.match?(/\A[A-Z0-9]{3,10}\z/)
    csv = get("#{HOST}/download/#{id}/1000000", read_timeout: 300)
    raise Error, "#{date} 的榜单不完整" unless csv.start_with?("1,") && csv.count("\n") > MIN_LINES
    FileUtils.mkdir_p(dir)
    File.binwrite("#{path}.part", csv)
    File.rename("#{path}.part", path)
    path
  rescue JSON::ParserError, SocketError, SystemCallError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError => e
    raise Error, "下载 #{date} 的榜单失败（#{e.class}）"
  end

  # Next week needs only this week's file.
  def prune(before:)
    Dir[dir.join("*.csv")].each { |f| File.delete(f) if File.basename(f, ".csv") < before.iso8601 }
  end

  def get(url, read_timeout: 30, redirects: 1, tries: 4)
    uri = URI(url)
    sleep PAUSE
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 20, read_timeout: read_timeout) do |http|
      http.request_get(uri.request_uri, "User-Agent" => "RisingSites data import")
    end
    if res.is_a?(Net::HTTPRedirection) && redirects.positive?
      to = URI.join(url, res["location"])
      return get(to.to_s, read_timeout: read_timeout, redirects: redirects - 1, tries: tries) if to.host == uri.host && to.scheme == "https"
    end
    if res.code == "429" && tries > 1
      sleep BUSY_WAIT
      return get(url, read_timeout: read_timeout, redirects: redirects, tries: tries - 1)
    end
    raise Error, "Tranco 返回 #{res.code}" unless res.is_a?(Net::HTTPSuccess)
    res.body
  end
end
