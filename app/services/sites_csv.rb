# CSV downloads of boards, country pages, monthly reports and one site's history.
# Visits are RisingSites' estimates from the Tranco rank (see /methodology).
# Starts with a UTF-8 byte order mark so Excel opens Chinese and Japanese names correctly.
module SitesCsv
  MAX_ROWS = 5_000
  BOM = "﻿"
  SITE_HEADERS = %w[data_month rank domain name category country monthly_visits_estimate growth_3m first_seen registered].freeze

  module_function

  def sites(scope, month: DataMonth.current)
    rows = scope.limit([scope.limit_value || MAX_ROWS, MAX_ROWS].min).pluck(:latest_rank, :domain, :name, :category, :country, :latest_visits, :growth_3m, :first_seen_on, :registered_on)
    build(SITE_HEADERS) do |csv|
      rows.each do |rank, domain, name, cat, country, visits, growth, first, reg|
        csv << [ month.strftime("%Y-%m"), rank, domain, name, cat, country, visits, growth&.round(4), first, reg ]
      end
    end
  end

  def report(report)
    lists = { "top" => report.top(100), "risers" => report.risers(100), "newcomers" => report.newcomers(100), "fallers" => report.fallers(50) }
    build(%w[data_month list position domain name category rank prev_rank monthly_visits_estimate prev_visits growth]) do |csv|
      lists.each do |list, entries|
        entries.each_with_index do |e, i|
          csv << [ report.month.strftime("%Y-%m"), list, i + 1, e.site.domain, e.site.name, e.site.category, e.rank, e.prev_rank,
                   e.visits, e.prev_visits, e.growth&.round(4) ]
        end
      end
    end
  end

  def history(site)
    build(%w[month domain rank monthly_visits_estimate]) do |csv|
      site.monthly_ranks.each { |r| csv << [ r.month.strftime("%Y-%m"), site.domain, r.rank, r.visits ] }
    end
  end

  # What changed on a member's watched sites.
  def changes(list)
    build(%w[date domain change from to added removed]) do |csv|
      list.each do |c|
        d = c.details
        added = c.kind == "pages" ? d["urls"] : d["added"]
        csv << [ c.created_at.to_date, c.site.domain, c.kind, d["from"], d["to"], Array(added).join(" | "), Array(d["removed"]).join(" | ") ]
      end
    end
  end

  def paid_starts(list)
    build(%w[date domain name payment_services]) { |csv| list.each { |x| csv << [ x.created_at.to_date, x.site.domain, x.site.name, x.providers.join(" | ") ] } }
  end

  # The whole-site check, one line per page and problem.
  def problems(site, scan)
    build(%w[checked domain problem page]) do |csv|
      (scan&.report || {}).fetch("problems", {}).each { |kind, p| p["urls"].each { |u| csv << [ scan.scanned_at.to_date, site.domain, kind, u ] } }
    end
  end

  def build(headers)
    rows = [headers]
    yield rows
    BOM + rows.map { |fields| fields.map { |f| cell(f) }.join(",") + "\r\n" }.join
  end

  # RFC 4180 quoting. Names and descriptions come from crawled pages, so a cell that
  # starts like a formula (=, +, -, @) gets a leading ' to stop spreadsheets running it.
  def cell(value)
    text = value.to_s
    text = "'#{text}" if value.is_a?(String) && text.match?(/\A[=+\-@\t\r]/)
    text.match?(/[",\r\n]/) ? %("#{text.gsub('"', '""')}") : text
  end
end
