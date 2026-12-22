require "net/http"

# Free rankings kept week by week, so a ranking of our own can be built from them later with
# real history behind it (Majestic only offers today's list). Nothing on the site uses them yet.
#   majestic  CC BY 3.0, by links, daily      → majestic-YYYY-MM-DD.csv.gz
#   umbrella  Cisco, by DNS lookups, daily    → umbrella-YYYY-MM-DD.csv.gz (no licence stated: ask before charging for it)
#   crux      Chrome UX Report, CC BY 4.0, by visits, monthly, in rank groups → crux-YYYYMM.csv.gz
# Every file holds "rank,name" lines, in storage/free-lists/ (about 30 MB a week).
module FreeLists
  Error = Class.new(StandardError)
  MIN_LINES = 900_000
  URLS = {
    "majestic" => "https://downloads.majestic.com/majestic_million.csv",
    "umbrella" => "https://s3-us-west-1.amazonaws.com/umbrella-static/top-1m.csv.zip",
    "crux" => "https://raw.githubusercontent.com/zakird/crux-top-lists/main/data/global/%s.csv.gz"
  }.freeze
  NET_ERRORS = [ SocketError, SystemCallError, Net::OpenTimeout, Net::ReadTimeout, OpenSSL::SSL::SSLError, EOFError, Zlib::Error ].freeze

  module_function

  def dir = Rails.root.join(ENV.fetch("FREE_LISTS_DIR", "storage/free-lists"))

  # Saves what isn't there yet for the week. Returns [names saved, problems]; one list
  # failing doesn't stop the others.
  def save!(week, fetch: method(:download))
    FileUtils.mkdir_p(dir)
    saved = []
    problems = []
    targets(week).each do |name, target, url|
      raw = "#{target}.download"
      next if target.exist?
      next if fetch.call(url, raw) == :missing && name == "crux" # last month's comes out mid-month
      pack(name, raw, target)
      saved << name
    rescue Error, *NET_ERRORS => e
      problems << "#{name}：#{e.is_a?(Error) ? e.message : "下载失败（#{e.class}）"}"
    ensure
      FileUtils.rm_f([ raw, "#{target}.part" ])
    end
    [ saved, problems ]
  end

  def targets(week)
    month = week.prev_month.strftime("%Y%m")
    [ [ "majestic", dir.join("majestic-#{week.iso8601}.csv.gz"), URLS["majestic"] ],
      [ "umbrella", dir.join("umbrella-#{week.iso8601}.csv.gz"), URLS["umbrella"] ],
      [ "crux", dir.join("crux-#{month}.csv.gz"), format(URLS["crux"], month) ] ]
  end

  def summary
    files = Dir[dir.join("*.csv.gz")]
    { files: files.size, bytes: files.sum { |f| File.size(f) } }
  end

  # Streams to disk (the biggest is 80 MB). :missing for a 404.
  def download(url, path)
    uri = URI(url)
    Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 20, read_timeout: 120) do |http|
      http.request_get(uri.request_uri, "User-Agent" => "RisingSites data import") do |res|
        return :missing if res.is_a?(Net::HTTPNotFound)
        raise Error, "对方返回 #{res.code}" unless res.is_a?(Net::HTTPSuccess)
        File.open(path, "wb") { |f| res.read_body { |chunk| f << chunk } }
      end
    end
    :saved
  end

  # Rewrites a download as "rank,name" lines; a short or odd file is refused, so a bad
  # download never takes the place of a week's list.
  def pack(name, raw, target)
    count = 0
    Zlib::GzipWriter.open("#{target}.part") do |out|
      each_row(name, raw) do |rank, site|
        next unless rank.to_s.match?(/\A\d+\z/) && site.present?
        out.write("#{rank},#{site}\n")
        count += 1
      end
    end
    raise Error, "文件不完整（#{count} 行）" if count < min_lines
    File.rename("#{target}.part", target)
  end

  def min_lines = Rails.env.test? ? 2 : MIN_LINES

  def each_row(name, raw)
    case name
    when "majestic" then File.foreach(raw, encoding: "UTF-8") { |l| yield l.scrub.split(",", 4).values_at(0, 2) }
    when "crux" then Zlib::GzipReader.open(raw) { |io| io.each_line { |l| yield l.strip.split(",", 2).reverse } }
    when "umbrella"
      IO.popen([ "unzip", "-p", raw ]) { |io| io.each_line { |l| yield l.strip.split(",", 2) } }
      raise Error, "压缩包打不开" unless $?.success?
    end
  end
end
