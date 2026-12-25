require "test_helper"

# Grok connects to /mcp, reads, and suggests changes; the owner agrees in the console.
class AgentAccessTest < ActionDispatch::IntegrationTest
  BACK = "https://grok.com/connectors/callback".freeze
  PROOF = "v" * 50

  setup do
    build_world
    Setting.update_all_from({ "agent.direct" => false }) # most tests: every change waits
    @key, @token = AgentKey.make_key!("Grok Bot")
  end

  def rpc(method, params = {}, token: @token, id: 1)
    post "/mcp", params: { jsonrpc: "2.0", id: id, method: method, params: params }.compact.to_json,
                 headers: { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream", "Authorization" => ("Bearer #{token}" if token) }.compact
    response.parsed_body if response.body.present?
  end

  # => [result, refused?]
  def tool(name, args = {}, token: @token)
    r = rpc("tools/call", { name: name, arguments: args }, token: token)["result"]
    text = r["content"][0]["text"]
    [ r["isError"] ? text : JSON.parse(text), r["isError"] ]
  end

  def sign_in = post("/admin/api/session", params: { email: "admin", password: "admin" }, as: :json)
  def approve(id, **body) = post("/admin/api/agent/changes/#{id}/approve", params: body, as: :json)

  def register(uris = [ BACK ])
    post "/oauth/register", params: { client_name: "Grok", redirect_uris: uris }, as: :json
    response.parsed_body["client_id"]
  end

  def ask(client_id, **more)
    { client_id: client_id, redirect_uri: BACK, response_type: "code", code_challenge_method: "S256", state: "xyz",
      code_challenge: Base64.urlsafe_encode64(Digest::SHA256.digest(PROOF), padding: false) }.merge(more)
  end

  def code_for(client_id)
    post "/admin/api/agent/authorize", params: ask(client_id), as: :json
    assert_response :success
    back = URI.parse(response.parsed_body["redirect"])
    assert_equal BACK, "#{back.scheme}://#{back.host}#{back.path}"
    q = Rack::Utils.parse_query(back.query)
    assert_equal "xyz", q["state"]
    q["code"]
  end

  def swap(**params)
    post "/oauth/token", params: params
    response.parsed_body
  end

  test "nothing answers without a valid key" do
    [ nil, "rsk_wrong", "nonsense" ].each do |t|
      rpc("tools/list", token: t)
      assert_response :unauthorized
      where = response.headers["WWW-Authenticate"][/resource_metadata="([^"]+)"/, 1]
      assert_equal "http://www.example.com/.well-known/oauth-protected-resource/mcp", where
      [ where, where.delete_suffix("/mcp") ].each { |u| get u; assert_equal "http://www.example.com/mcp", response.parsed_body["resource"] }
    end
    @key.revoke!
    rpc("tools/list")
    assert_response :unauthorized
    old, token = AgentKey.make_key!("old")
    old.update!(expires_at: 1.minute.ago)
    rpc("tools/list", token: token)
    assert_response :unauthorized
    get "/mcp"
    assert_response :method_not_allowed
    %w[agent agent/pending agent/authorize].each { |p| get "/admin/api/#{p}"; assert_response :unauthorized, p }
  end

  test "the protocol: start, list, ping, notifications and mistakes" do
    r = rpc("initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "grok" } })
    assert_equal "2025-06-18", r.dig("result", "protocolVersion")
    assert_equal "2025-11-25", rpc("initialize", { protocolVersion: "1999-01-01" }).dig("result", "protocolVersion")
    assert_equal({}, rpc("ping")["result"])
    rpc("notifications/initialized", {}, id: nil)
    assert_response :accepted
    tools = rpc("tools/list").dig("result", "tools")
    assert_equal AgentTools::TOOLS.keys, tools.map { |t| t["name"] }
    tools.each { |t| assert_equal !t["name"].match?(/propose|withdraw|undo/), t.dig("annotations", "readOnlyHint"), t["name"] }
    assert_equal(-32601, rpc("nope").dig("error", "code"))
    assert_equal(-32602, rpc("tools/call", { name: "instance_eval", arguments: {} }).dig("error", "code"))
    post "/mcp", params: "{oops", headers: { "Content-Type" => "text/plain", "Authorization" => "Bearer #{@token}" }
    assert_response :bad_request
  end

  test "signing in from Grok: consent, code, tokens and renewal" do
    get "/.well-known/oauth-protected-resource/mcp"
    assert_equal "http://www.example.com/mcp", response.parsed_body["resource"]
    get "/.well-known/oauth-authorization-server"
    assert_equal "http://www.example.com/admin/oauth/authorize", response.parsed_body["authorization_endpoint"]

    client = register
    assert_response :created
    sign_in
    get "/admin/api/agent/authorize", params: ask(client)
    assert_equal({ "name" => "Grok", "host" => "grok.com", "known" => true, "direct" => false }, response.parsed_body)

    base = { grant_type: "authorization_code", client_id: client, redirect_uri: BACK, code_verifier: PROOF }
    assert_equal "invalid_grant", swap(**base, code: "")["error"]
    # A wrong proof burns the code.
    code = code_for(client)
    assert_equal "invalid_grant", swap(**base, code: code, code_verifier: "w" * 50)["error"]
    assert_equal "invalid_grant", swap(**base, code: code)["error"]
    assert_equal "invalid_grant", swap(**base, code: code_for(client), client_id: register([ "https://x.ai/other" ]))["error"]
    late = code_for(client)
    travel(6.minutes) { assert_equal "invalid_grant", swap(**base, code: late)["error"] }

    code = code_for(client)
    t = swap(**base, code: code)
    assert_response :success
    assert_equal "invalid_grant", swap(**base, code: code)["error"], "a code works once"
    assert_equal "2026-11", tool("site_overview", token: t["access_token"])[0]["data_month"]
    rpc("ping", token: t["refresh_token"])
    assert_response :unauthorized, "a refresh token is no key"
    travel(9.hours) { rpc("ping", token: t["access_token"]); assert_response :unauthorized }

    renew = ->(token) { swap(grant_type: "refresh_token", client_id: client, refresh_token: token) }
    t2 = renew.(t["refresh_token"])
    assert t2["access_token"]
    assert renew.(t["refresh_token"])["access_token"], "a repeated refresh right away is fine"
    travel 5.minutes
    assert_equal "invalid_grant", renew.(t["refresh_token"])["error"]
    rpc("ping", token: t2["access_token"])
    assert_response :unauthorized, "an old refresh token coming back ends the access"
  end

  test "requests for access that can't be allowed" do
    [ [ "javascript:alert(1)" ], [ "http://grok.com/cb" ], [ "https://a.com/#x" ], [ "https://u:p@a.com/" ], [] ].each do |uris|
      register(uris)
      assert_response :bad_request, uris.inspect
    end
    sign_in
    client = register
    [ ask(client, redirect_uri: "https://evil.example/cb"), ask("forged"), ask(client, code_challenge: ""), ask(client, code_challenge_method: "plain") ].each do |bad|
      get "/admin/api/agent/authorize", params: bad
      assert_response :unprocessable_content
      post "/admin/api/agent/authorize", params: bad, as: :json
      assert_response :unprocessable_content
    end
    assert_equal 0, AgentKey.where(kind: "oauth").count
    other = register([ "https://evil.example/cb" ])
    get "/admin/api/agent/authorize", params: ask(other, redirect_uri: "https://evil.example/cb")
    assert_equal false, response.parsed_body["known"]
    local = register([ "http://127.0.0.1:5000/cb" ])
    get "/admin/api/agent/authorize", params: ask(local, redirect_uri: "http://127.0.0.1:6123/cb")
    assert_response :success
  end

  test "coming from Grok's site keeps the console signed in" do
    sign_in
    get "/admin/oauth/authorize?client_id=a&x=%22%3E%3Cscript%3E", headers: { "Sec-Fetch-Site" => "cross-site" }
    assert_nil response.headers["Set-Cookie"]
    assert_includes response.body, "http-equiv=\"refresh\""
    assert_not_includes response.body, "<script"
    get "/admin/oauth/authorize?client_id=a", headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_includes response.body, "id=\"root\""
  end

  test "a suggested article waits, then goes live when the owner agrees" do
    refute tool("propose_article", { locale: "en", slug: "ai-tools", title: "AI tools", body: "## Hello\n\nText.", publish: true, reason: "新文章" })[1]
    change = AgentChange.last
    assert_equal 0, Article.count
    assert tool("propose_article", { locale: "en", slug: "ai-tools", title: "Again", body: "x" })[1], "the same new article twice"
    sign_in
    get "/admin/api/agent"
    assert_equal [ change.id ], response.parsed_body["waiting"].map { |c| c["id"] }
    approve(change.id)
    assert_response :success
    get "/en/articles/ai-tools"
    assert_response :success
    approve(change.id)
    assert_response :unprocessable_content
    assert_equal "applied", tool("list_changes")[0][0]["status"]

    # A later edit by hand is not lost unseen.
    article = Article.last
    tool("propose_article", { id: article.id, title: "Better title" })
    article.update!(title: "By hand")
    approve(AgentChange.last.id)
    assert_response :conflict
    assert_equal "By hand", article.reload.title
    approve(AgentChange.last.id, force: true)
    assert_equal "Better title", article.reload.title
    assert article.published?

    tool("propose_article", { id: article.id, title: "Gone" })
    article.destroy!
    get "/admin/api/agent"
    assert response.parsed_body["waiting"][0]["gone"]
    approve(AgentChange.last.id)
    assert_response :unprocessable_content
  end

  test "sites, page SEO and settings" do
    tool("propose_site", { domain: "https://GitHub.com/", name: "GitHub!", country: "us" })
    tool("propose_seo_page", { path: "/en/trending", title: "Rising now" })
    Setting.update_all_from({ "seo.titles" => { "zh" => "中文标题", "en" => "Old" } })
    tool("propose_settings", { settings: { "seo.titles" => { "en" => "New" }, "site.notice" => false } })
    assert_equal "GitHub", @github.reload.name
    sign_in
    AgentChange.order(:id).each { |c| approve(c.id); assert_response :success, c.kind }
    assert_equal [ "GitHub!", "US", true ], [ @github.reload.name, @github.country, @github.reviewed_at.present? ]
    assert_equal "Rising now", SeoPage.find_by(path: "/en/trending").title
    assert_equal({ "zh" => "中文标题", "en" => "New" }, Setting.get("seo.titles").compact_blank)
    assert_equal false, Setting.get("site.notice")
  end

  test "what it must not touch or see stays closed" do
    Setting.update_all_from({ "mail.resend_api_key" => "re_very_secret", "billing.price_month" => "9" })
    User.create!(email: "private@example.com", password: "correct horse", locale: "en")
    (Setting::FIELDS.keys - AgentChange::SETTINGS.keys).each { |k| assert tool("propose_settings", { settings: { k => "x" } })[1], k }
    assert AgentChange::SETTINGS.keys.none? { |k| Setting.secret?(k) || k.start_with?("billing.", "mail.", "login.", "analytics.") }
    assert tool("propose_site", { domain: "github.com", latest_rank: 1 })[1]
    assert tool("propose_article", { locale: "en", slug: "x", title: "t", body: "b", cover_url: "https://a.com/a.png" })[1]
    seen = %w[site_overview list_articles list_seo_pages get_settings list_changes].map { |t| tool(t); response.body }.join
    [ "re_very_secret", "private@example.com", "billing.", "resend" ].each { |s| assert_not_includes seen, s }
  end

  test "a data update starts only when the owner agrees" do
    travel_to Time.utc(2027, 1, 5, 6)
    status = tool("update_status")[0]
    assert_equal [ "2026-11", "2026-12-01", nil ], [ status["data_month"], status["monthly"]["covers"], status["monthly"]["open"] ]
    assert tool("propose_update", { kind: "lists" })[1]
    refute tool("propose_update", { kind: "monthly", reason: "12 月的数据还没有" })[1]
    assert tool("propose_update", { kind: "monthly" })[1], "asked twice"
    assert_equal 0, UpdateRun.count
    Setting.update_all_from({ "updates.monthly_email" => true })
    sign_in
    get "/admin/api/agent"
    row = response.parsed_body["waiting"][0]
    assert_equal [ "月度数据和月报（2026-12）", [ "自动给订阅用户发月报邮件" ] ], row.values_at("title", "sends")

    Dir.mktmpdir do |dir|
      ENV["SCHEDULER_STATE"] = dir
      change = AgentChange.last
      # Made by itself in the meantime: ask again before running it twice.
      UpdateRun.create!(kind: "monthly", period: "2026-12-01", status: "done")
      approve(change.id)
      assert_response :conflict
      approve(change.id, force: true)
      assert_response :success
      assert_equal [ "monthly", "requested", true ], UpdateRun.newest.first.values_at(:kind, :status, :manual)
      assert_path_exists "#{dir}/update.requested"
      assert_equal "requested", tool("update_status")[0]["monthly"]["open"]
      assert tool("propose_update", { kind: "monthly" })[1], "already queued"
    ensure
      ENV.delete("SCHEDULER_STATE")
    end
  end

  test "direct changes are live at once and can be undone" do
    Setting.where(key: "agent.direct").delete_all # on unless switched off
    Current.settings = nil
    r = tool("propose_article", { locale: "en", slug: "ai-tools", title: "AI tools", body: "Text.", publish: true })[0]
    assert_equal [ "applied", "/en/articles/ai-tools" ], r.values_at("status", "url")
    get "/en/articles/ai-tools"
    assert_response :success
    article = Article.last
    assert_equal "applied", tool("propose_article", { id: article.id, title: "Second" })[0]["status"]
    second = AgentChange.last
    assert_equal "applied", tool("propose_site", { domain: "github.com", name: " GitHub! ", country: "jp" })[0]["status"]
    site = AgentChange.last
    assert_equal [ "GitHub!", "JP" ], [ @github.reload.name, @github.country ]
    tool("propose_settings", { settings: { "seo.titles" => { "en" => " New " }, "ads.currency" => "EUR" } })
    settings = AgentChange.last
    assert_equal({ "en" => "New" }, Setting.get("seo.titles"))
    tool("propose_seo_page", { path: "/en/trending", title: "Rising" })
    seo = AgentChange.last

    sign_in
    [ second, site, settings, seo ].each { |c| post "/admin/api/agent/changes/#{c.id}/undo", as: :json; assert_response :success, "#{c.kind} #{response.body}" }
    Current.settings = nil
    assert_equal [ "AI tools", "GitHub", "US" ], [ article.reload.title, @github.reload.name, @github.country ]
    assert_equal [ true, "USD" ], [ Setting.get("seo.titles").blank?, Setting.get("ads.currency") ]
    assert SeoPage.find_by(path: "/en/trending").title.blank?
    post "/admin/api/agent/changes/#{site.id}/undo", as: :json
    assert_response :unprocessable_content, "only once"

    # Changed by hand since: ask first.
    tool("propose_site", { domain: "github.com", name: "Again" })
    @github.reload.update!(name: "By hand")
    assert tool("undo_change", { id: AgentChange.last.id })[1]
    post "/admin/api/agent/changes/#{AgentChange.last.id}/undo", as: :json
    assert_response :conflict
    post "/admin/api/agent/changes/#{AgentChange.last.id}/undo", params: { force: true }, as: :json
    assert_equal "GitHub", @github.reload.name

    first = AgentChange.where(kind: "article").first
    _, other = AgentKey.make_key!("other")
    assert tool("undo_change", { id: first.id }, token: other)[1]
    refute tool("undo_change", { id: first.id })[1]
    refute article.reload.published?
    get "/admin/api/agent"
    assert_response :success
  end

  test "a few direct changes still wait for the owner" do
    Setting.update_all_from({ "agent.direct" => true })
    [ [ "propose_site", { domain: "github.com", hidden: true } ], [ "propose_settings", { settings: { "seo.indexing" => true } } ],
      [ "propose_settings", { settings: { "updates.monthly_email" => true, "site.notice" => false } } ], [ "propose_settings", { settings: { "updates.weekly_social" => true } } ] ].each do |name, args|
      r = tool(name, args)[0]
      assert_equal "pending", r["status"], args.inspect
      assert r["note"].present?
    end
    refute @github.reload.hidden
    assert Setting.get("site.notice")
    assert tool("propose_settings", { settings: { "agent.direct" => false } })[1], "not its own switch"
    AgentChange.insert_all!(Array.new(AgentChange::MAX_DIRECT) { { agent_key_id: @key.id, kind: "site", target: "x", payload: {}, status: "applied", direct: true, decided_at: Time.current } })
    assert_equal "pending", tool("propose_site", { domain: "github.com", name: "Flood" })[0]["status"]
  end

  test "reading the weekly and monthly reports" do
    assert tool("get_report", { kind: "weekly" })[1], "none yet"
    row = ->(s) { [ s.id, 3000, 900_000, 6000, 500_000 ] }
    data = { stats: { sites: 1000, newcomers: 5, up: 400, down: 300 }, risers: [ row.(@jp[0]), row.(@hidden) ], entered: [], fallers: [], categories: [ { key: "dev", count: 12, growth: 0.031 } ] }
    %w[2026-12-14 2026-12-21].each { |w| WeeklyReport.create!(week: w, prev_week: Date.parse(w) - 7, data: data) }
    r = tool("get_report", { kind: "weekly" })[0]
    assert_equal [ "2026-12-21", "/weekly/2026-12-21", 1000, [ "2026-12-14" ] ], [ r["issue"], r["url"], r["totals"]["sites"], r["other_issues"] ]
    assert_equal [ [ "jp1.example.jp", 900_000, 6000, "+80%" ] ], r["risers"].map { |e| e.values_at("domain", "visits", "rank_before", "growth") }, "hidden sites stay out"
    get r["url"]
    assert_includes response.body, "80%"
    assert_equal "2026-12-14", tool("get_report", { kind: "weekly", issue: "2026-12-14" })[0]["issue"]
    m = tool("get_report", { kind: "monthly" })[0]
    assert_equal [ "2026-11", %w[2026-10 2026-11] ], m.values_at("issue", "compares")
    assert m["fallers"].any? && m["categories"].any?
    [ m["fallers"], m["top"], r["risers"] ].each { |x| x.each { |e| assert_not_includes %w[adult.example hidden.example spam.example], e["domain"] } }
    [ [ "weekly", "2026-12-20" ], [ "weekly", "x" ], [ "monthly", "2020-01" ], [ "daily", nil ] ].each { |k, i| assert tool("get_report", { kind: k, issue: i }.compact)[1], "#{k} #{i}" }
  end

  test "bad values are refused with a reason" do
    [ [ "propose_settings", { settings: { "site.notice" => "no" } } ], [ "propose_settings", { settings: { "updates.monthly_day" => "31" } } ],
      [ "propose_settings", { settings: {} } ], [ "propose_site", { domain: "github.com", country: "USA" } ], [ "propose_site", { domain: "github.com", name: "GitHub" } ],
      [ "propose_site", { domain: "none.example", name: "x" } ], [ "propose_site", { domain: "github.com", category: "nope" } ], [ "propose_article", { locale: "en" } ],
      [ "propose_article", { id: 9_999, title: "x" } ], [ "get_article", { id: "1" } ], [ "get_article", {} ], [ "find_sites", { q: "a\0" } ], [ "propose_seo_page", { path: "x y", title: "t" } ] ].each do |name, args|
      text, refused = tool(name, args)
      assert refused, "#{name} #{args}"
      assert text.present?
    end
    assert_equal 0, AgentChange.count
  end

  test "taking back only one's own suggestion" do
    tool("propose_site", { domain: "github.com", name: "New" })
    id = AgentChange.last.id
    _, other = AgentKey.make_key!("other")
    assert tool("withdraw_change", { id: id }, token: other)[1]
    assert_equal [], tool("list_changes", {}, token: other)[0]
    refute tool("withdraw_change", { id: id })[1]
    sign_in
    approve(id)
    assert_response :unprocessable_content
    assert_equal "GitHub", @github.reload.name
  end

  test "keys are made and ended in the console" do
    sign_in
    post "/admin/api/agent/keys", params: { name: " " }, as: :json
    assert_response :unprocessable_content
    post "/admin/api/agent/keys", params: { name: "Bot 2" }, as: :json
    made = response.parsed_body
    refute tool("site_overview", token: made["token"])[1]
    get "/admin/api/agent"
    assert_not_includes response.body, made["token"]
    delete "/admin/api/agent/keys/#{made["id"]}"
    rpc("ping", token: made["token"])
    assert_response :unauthorized
  end
end
