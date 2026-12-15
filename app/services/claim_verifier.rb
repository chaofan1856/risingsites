require "resolv"

# Checks the three ways an owner can prove a site is theirs, cheapest first:
# a DNS TXT record, a text file at the site root, or a meta tag on the homepage.
class ClaimVerifier
  def initialize(claim)
    @claim = claim
    @domain = claim.site.domain
    @crawl = HomepageCrawl.new(@domain)
  end

  # "dns", "file" or "meta" when one of them holds the code, else nil.
  # The three checks run side by side; the first that holds wins, in this order.
  def call
    checks = { "dns" => -> { dns? }, "file" => -> { file? }, "meta" => -> { meta? } }
    threads = checks.transform_values { |check| Thread.new { check.call rescue false } }
    threads.each_value { |t| t.join(15) }
    threads.find { |_, t| !t.alive? && t.value }&.first
  end

  private

  def dns?
    Resolv::DNS.open do |dns|
      dns.timeouts = 4
      dns.getresources(@domain, Resolv::DNS::Resource::IN::TXT).any? { |r| r.strings.join.strip == @claim.dns_record }
    end
  rescue StandardError
    false
  end

  def file?
    page = first_answer("/#{@claim.file_name}") or return false
    !page[:blocked] && page[:body].to_s.include?(@claim.code) && @crawl.send(:same_site?, page[:host])
  end

  def meta?
    page = first_answer("/") or return false
    page[:html] && @crawl.send(:same_site?, page[:host]) && @crawl.send(:meta, page[:body], "risingsites-verification") == @claim.code
  end

  # The www and plain-http forms are only tried when the one before didn't answer at all.
  def first_answer(path)
    hosts.each do |base|
      page = @crawl.send(:fetch, URI("#{base}#{path}"))
      return page if page
    end
    nil
  end

  def hosts = ["https://#{@domain}", "https://www.#{@domain}", "http://#{@domain}"]
end
