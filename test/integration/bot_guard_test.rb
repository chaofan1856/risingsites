require "test_helper"

class BotGuardTest < ActionDispatch::IntegrationTest
  BROWSER = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"

  setup do
    build_world
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    freeze_time # counters are per clock minute; a run crossing one would reset them
  end

  teardown { Rails.cache = @cache }

  def visit(path, ip: "203.0.113.7", agent: BROWSER, headers: {})
    get path, env: { "REMOTE_ADDR" => ip }, headers: { "User-Agent" => agent }.merge(headers)
  end

  test "people browse normally" do
    visit "/"
    assert_response :success
  end

  test "scraping tools and harvesting crawlers are refused" do
    ["python-requests/2.32", "curl/8.4.0", "Mozilla/5.0 (compatible; AhrefsBot/7.0)", "Mozilla/5.0 HeadlessChrome/120", ""].each do |agent|
      visit "/", agent: agent
      assert_response :forbidden, agent
    end
  end

  test "too many pages a minute get the slow-down page" do
    BotGuard::PER_MINUTE.times { visit "/categories" }
    assert_response :success
    visit "/categories"
    assert_response :too_many_requests
    visit "/categories", ip: "203.0.113.8"
    assert_response :success, "another visitor is not affected"
  end

  test "search engines get a larger allowance" do
    (BotGuard::PER_MINUTE + 5).times { visit "/categories", agent: "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)" }
    assert_response :success
  end

  test "the hidden trap link blocks that visitor, and robots.txt warns crawlers off it" do
    visit BotGuard::TRAP_PATH
    assert_response :forbidden
    visit "/"
    assert_response :forbidden
    visit "/", ip: "203.0.113.9"
    assert_response :success
    assert_includes response.body, %(href="#{BotGuard::TRAP_PATH}")
    get "/robots.txt"
    assert_includes response.body, "User-agent: GPTBot\nDisallow: /"
  end

  test "health checks and the warm-up from private addresses are never limited" do
    (BotGuard::PER_MINUTE + 5).times { visit "/categories", ip: "172.18.0.1", agent: "curl/8.4.0" }
    assert_response :success
  end

  test "the visitor address comes from Cloudflare's header chain, not the edge" do
    BotGuard::PER_MINUTE.times { visit "/categories", ip: "172.18.0.5", headers: { "X-Forwarded-For" => "198.51.100.1, 162.158.1.1" } }
    visit "/categories", ip: "172.18.0.5", headers: { "X-Forwarded-For" => "198.51.100.1, 162.158.1.1" }
    assert_response :too_many_requests
    visit "/categories", ip: "172.18.0.5", headers: { "X-Forwarded-For" => "198.51.100.2, 162.158.1.1" }
    assert_response :success, "a different visitor behind the same Cloudflare edge"
  end

  test "behind a Traefik that rewrote X-Forwarded-For, CF-Connecting-IP names the visitor" do
    edge = { "X-Forwarded-For" => "162.158.1.1" }
    BotGuard::PER_MINUTE.times { visit "/categories", ip: "172.18.0.5", headers: edge.merge("CF-Connecting-IP" => "198.51.100.3") }
    visit "/categories", ip: "172.18.0.5", headers: edge.merge("CF-Connecting-IP" => "198.51.100.3")
    assert_response :too_many_requests
    visit "/categories", ip: "172.18.0.5", headers: edge.merge("CF-Connecting-IP" => "198.51.100.4")
    assert_response :success
  end

  test "a forged CF-Connecting-IP from outside Cloudflare is ignored" do
    BotGuard::PER_MINUTE.times { |i| visit "/categories", ip: "203.0.113.50", headers: { "CF-Connecting-IP" => "198.51.100.#{i % 200}" } }
    visit "/categories", ip: "203.0.113.50", headers: { "CF-Connecting-IP" => "198.51.100.250" }
    assert_response :too_many_requests
  end
end
