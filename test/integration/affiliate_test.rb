require "test_helper"

# Registrar links on the domain check: counted at /go/…, affiliate links from the admin.
class AffiliateTest < ActionDispatch::IntegrationTest
  BROWSER = { "User-Agent" => "Mozilla/5.0 (Macintosh) Safari/605" }.freeze

  # Every name is free, with no network lookups.
  def with_all_free
    orig = %i[check servers].to_h { |m| [m, TldCheck.instance_method(m)] }
    TldCheck.define_method(:servers) { {} }
    TldCheck.define_method(:check) { |d| TldCheck::Result.new(domain: d, tld: d.split(".").last, status: :free) }
    yield
  ensure
    orig.each { |m, fn| TldCheck.define_method(m, fn) }
  end

  test "go link counts a click and sends the visitor to the registrar" do
    get "/go/namecheap", params: { d: "bluequokka.com" }, headers: BROWSER
    assert_redirected_to "https://www.namecheap.com/domains/registration/results/?domain=bluequokka.com"
    assert_equal "no-store", response.headers["Cache-Control"]
    get "/go/namecheap", params: { d: "other.io" }, headers: BROWSER
    get "/go/porkbun", params: { d: "bluequokka.com" }, headers: { "User-Agent" => "Googlebot/2.1" }
    assert_redirected_to "https://porkbun.com/checkout/search?q=bluequokka.com"
    assert_equal({ "namecheap" => 2 }, AffiliateClick.group(:registrar).sum(:clicks))

    get "/go/evil", params: { d: "bluequokka.com" }, headers: BROWSER
    assert_response :not_found
    ["", "javascript:alert(1)", "evil.com/path", "a b.com", "https://x.com", "nodot"].each do |d|
      get "/go/namecheap", params: { d: d }, headers: BROWSER
      assert_response :not_found, d
    end
  end

  test "affiliate links: {domain} and {url}, and they come first" do
    Setting.update_all_from({ "affiliate.spaceship" => "https://aff.example/spaceship?q={domain}&ref=42",
                            "affiliate.namecheap" => "https://namecheap.pxf.io/c/1/2/3?u={url}" })
    assert_equal %w[namecheap spaceship], Registrars.shown
    get "/go/spaceship", params: { d: "bluequokka.com" }, headers: BROWSER
    assert_redirected_to "https://aff.example/spaceship?q=bluequokka.com&ref=42"
    get "/go/namecheap", params: { d: "bluequokka.com" }, headers: BROWSER
    assert_redirected_to "https://namecheap.pxf.io/c/1/2/3?u=#{CGI.escape("https://www.namecheap.com/domains/registration/results/?domain=bluequokka.com")}"
    # Not in the admin: still the plain link.
    get "/go/porkbun", params: { d: "bluequokka.com" }, headers: BROWSER
    assert_redirected_to "https://porkbun.com/checkout/search?q=bluequokka.com"
  end

  test "domain check links go through /go and say so when they earn" do
    with_all_free do
      get "/tld-check", params: { name: "bluequokka" }
      assert_response :success
      assert_select "a[href='/go/namecheap?d=bluequokka.com'][rel~=sponsored]"
      assert_select "a[href='/go/porkbun?d=bluequokka.com']"
      assert_not_includes response.body, "namecheap.com/domains"
      assert_not_includes response.body, I18n.t("tld2.affiliate_note", locale: :zh)

      Setting.update_all_from({ "affiliate.dynadot" => "https://www.dynadot.com/domain/search?domain={domain}&rscreg=7" })
      get "/en/tld-check", params: { name: "bluequokka" }
      assert_select "a[href='/go/dynadot?d=bluequokka.com']", text: /Dynadot/
      assert_includes response.body, I18n.t("tld2.affiliate_note", locale: :en)
    end
    get "/robots.txt"
    assert_includes response.body, "Disallow: /go/" if Setting.get("seo.indexing")
  end

  test "admin: saves affiliate links, refuses bad ones, shows clicks" do
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    patch "/admin/api/settings/affiliate", params: { settings: { "affiliate.porkbun" => "http://no-https.example/{domain}" } }, as: :json
    assert_response :unprocessable_content
    patch "/admin/api/settings/affiliate", params: { settings: { "affiliate.porkbun" => "https://porkbun.com/x?q=nothing" } }, as: :json
    assert_response :unprocessable_content
    patch "/admin/api/settings/affiliate", params: { settings: { "affiliate.porkbun" => "https://porkbun.com/checkout/search?q={domain}&ref=me" } }, as: :json
    assert_response :success
    AffiliateClick.record!("porkbun")
    get "/admin/api/settings/affiliate", as: :json
    body = response.parsed_body
    assert_equal "https://porkbun.com/checkout/search?q={domain}&ref=me", body["affiliate.porkbun"]
    assert_equal 1, body.dig("clicks", "porkbun", "30")
    assert_equal "Porkbun", body.dig("names", "porkbun")
  end
end
