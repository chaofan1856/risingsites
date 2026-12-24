require "test_helper"

class CryptoPaymentTest < ActionDispatch::IntegrationTest
  # Stands in for NOWPayments: invoices made, and payments as their site would report them.
  class FakePay
    attr_reader :invoices, :payments
    attr_accessor :down

    def initialize
      @invoices = []
      @payments = {}
    end

    def invoice(params)
      raise NowPaymentsClient::Error, "down" if down
      @invoices << params
      { "id" => (4_000 + @invoices.size).to_s, "invoice_url" => "https://nowpayments.io/payment/?iid=#{4_000 + @invoices.size}" }
    end

    def payment(id)
      raise NowPaymentsClient::Error, "down" if down
      @payments.fetch(id.to_s)
    end

    def coins = %w[USDTTRC20 BTC]
    def minimum(_) = 9.5
  end

  setup do
    build_world
    @pay = pay = FakePay.new
    @real = CryptoBilling.method(:client)
    CryptoBilling.define_singleton_method(:client) { pay }
    Setting.update_all_from({ "billing.on" => true, "billing.crypto_api_key" => "KEY1234-KEY1234-KEY1234-KEY1234", "billing.crypto_ipn_secret" => "ipn-secret", "mail.resend_api_key" => "re_x" })
    @user = User.create!(email: "m@example.com", password: "correct horse", locale: "en")
    ActionMailer::Base.deliveries.clear
  end

  teardown { real = @real; CryptoBilling.define_singleton_method(:client) { real.call } }

  def sign_in = post("/login", params: { email: "m@example.com", password: "correct horse" }, headers: same_origin)

  def order!(interval = "month")
    post "/membership/crypto", params: { interval: interval }, headers: same_origin
    assert_match %r{\Ahttps://nowpayments\.io/payment/}, response.location
    @user.crypto_orders.order(:id).last
  end

  # What NOWPayments knows about a payment, and the message it sends about it.
  def pay(order, status, id: 501, amount: order.price, tell: true, secret: "ipn-secret", **more)
    @pay.payments[id.to_s] = { "payment_id" => id, "invoice_id" => order.invoice_id.to_i, "order_id" => order.token, "payment_status" => status, "price_amount" => amount,
                               "price_currency" => "usd", "pay_amount" => 9.01, "actually_paid" => 9.01, "pay_currency" => "usdttrc20" }
    return unless tell
    notify({ "payment_id" => id, "order_id" => order.token, "payment_status" => status, "parent_payment_id" => nil, "price_amount" => amount }.merge(more.stringify_keys), secret: secret)
  end

  def notify(data, secret: "ipn-secret")
    send_raw(JSON.generate(data), OpenSSL::HMAC.hexdigest("SHA512", secret, JSON.generate(data.sort.to_h)))
  end

  def send_raw(body, signature)
    post "/crypto/webhook", params: body, headers: { "Content-Type" => "application/json", "x-nowpayments-sig" => signature, "User-Agent" => "axios/1.6" }
  end

  test "buying a month: an order, their page, open once the payment is finished" do
    post "/membership/crypto", params: { interval: "month" }, headers: same_origin
    assert_match %r{/login}, response.location
    sign_in
    order = order!
    sent = @pay.invoices.sole
    assert_equal [ 9, "usd", order.token ], sent.values_at(:price_amount, :price_currency, :order_id)
    assert_equal "http://www.example.com/crypto/webhook", sent[:ipn_callback_url]
    assert_not_includes sent.to_json, "m@example.com"
    order!
    assert_equal 1, @pay.invoices.size, "the same page again"
    %w[waiting confirming confirmed sending].each do |s|
      pay(order, s)
      assert_response :ok
      assert_not @user.reload.member?, s
    end
    get "/membership/crypto/done", params: { order: order.token }
    assert_match(/data-refresh/, response.body)
    pay(order, "finished")
    assert @user.reload.member?
    assert_in_delta 1.month.from_now, @user.membership.crypto_until, 1.minute
    pay(order, "finished")
    assert_in_delta 1.month.from_now, @user.membership.reload.crypto_until, 1.minute, "told twice, counted once"
    get "/membership/crypto/done", params: { order: order.token }
    assert_no_match(/data-refresh/, response.body)
    get "/account/alerts"
    assert_response :success
    travel 32.days do
      assert_not @user.reload.member?
    end
  end

  test "extending adds time after what is left" do
    sign_in
    pay(order!, "finished", id: 1)
    get "/membership"
    assert_includes response.body, "/membership/crypto"
    pay(order!("year"), "finished", id: 2)
    assert_in_delta 13.months.from_now, @user.membership.reload.crypto_until, 1.day
  end

  test "messages: only signed ones count, and NOWPayments is asked itself" do
    sign_in
    order = order!
    pay(order, "finished", secret: "other")
    assert_response :bad_request
    send_raw("{}", "")
    assert_response :bad_request
    send_raw("not json", "x")
    assert_response :bad_request
    # Signed "finished", while their site says otherwise.
    pay(order, "waiting", tell: false)
    notify({ "payment_id" => 501, "order_id" => order.token, "payment_status" => "finished" })
    assert_response :ok
    # A payment that belongs to another order, or for less money.
    other = CryptoOrder.create!(user: @user, interval: "year", price: 90, invoice_id: "9999")
    pay(order, "finished", id: 7, tell: false)
    notify({ "payment_id" => 7, "order_id" => other.token, "payment_status" => "finished" })
    pay(order, "finished", id: 8, amount: 1)
    assert_not @user.reload.member?
    assert order.reload.review
    @pay.down = true
    notify({ "payment_id" => 501, "order_id" => order.token, "payment_status" => "finished" })
    assert_response :service_unavailable
    notify({ "payment_id" => 1, "order_id" => "nobody", "payment_status" => "finished" })
    assert_response :ok
  end

  test "the signature covers numbers, nested values and text exactly as sent" do
    body = '{"payment_id":5,"fee":{"serviceFee":1e-7,"currency":"btc","depositFee":0.09853637216235617},"actually_paid":0.00001,"order_id":"\u00e9/<x>","n":15}'
    text = '{"actually_paid":0.00001,"fee":{"currency":"btc","depositFee":0.09853637216235617,"serviceFee":1e-7},"n":15,"order_id":"é/<x>","payment_id":5}'
    assert CryptoBilling.message(body, OpenSSL::HMAC.hexdigest("SHA512", "ipn-secret", text))
    list = '{"b":[{"d":1,"c":2}],"a":null}'
    [ '{"a":null,"b":[{"c":2,"d":1}]}', '{"a":null,"b":{"0":{"c":2,"d":1}}}' ].each { |t| assert CryptoBilling.message(list, OpenSSL::HMAC.hexdigest("SHA512", "ipn-secret", t)) }
    assert_nil CryptoBilling.message(body, OpenSSL::HMAC.hexdigest("SHA512", "ipn-secret", text.sub("15", "16")))
  end

  test "too little, sent again, or paid twice: a person decides" do
    sign_in
    order = order!
    pay(order, "partially_paid")
    get "/membership/crypto/done", params: { order: order.token }
    assert_includes response.body, order.token
    assert_no_match(/data-refresh/, response.body)
    pay(order, "finished", id: 502, parent_payment_id: 501)
    assert_not @user.reload.member?, "any top-up is called finished"
    assert order.reload.review

    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    get "/admin/api/billing"
    row = response.parsed_body["orders"].sole
    assert_equal [ true, true, "m@example.com" ], row.values_at("review", "short", "email")
    2.times { post "/admin/api/billing/crypto-orders/#{order.id}/settle", params: { open: true }, as: :json }
    assert_in_delta 1.month.from_now, @user.reload.membership.crypto_until, 1.minute, "opened once"
    assert_not order.reload.review
    pay(order, "finished", id: 503)
    assert order.reload.review, "a second full payment"
    assert_in_delta 1.month.from_now, @user.membership.reload.crypto_until, 1.minute
  end

  test "a different coin on the same page, and a message that got lost" do
    sign_in
    order = order!
    pay(order, "waiting", id: 1)
    pay(order, "confirming", id: 2)
    pay(order, "finished", id: 2, tell: false)
    CryptoBilling.catch_up
    assert @user.reload.member?
  end

  test "not for people whose card renews; nobody pays by card while crypto time runs" do
    sign_in
    @user.create_membership!(customer_id: "cus_1", subscription_id: "sub_1", status: "active", paid_until: 10.days.from_now)
    get "/membership"
    assert_no_match(%r{/membership/crypto}, response.body)
    post "/membership/crypto", params: { interval: "month" }, headers: same_origin
    assert_redirected_to "/account#membership"
    @user.membership.update!(cancels: true)
    pay(order!, "finished")
    assert_in_delta 10.days.from_now + 1.month, @user.membership.reload.crypto_until, 1.day
    @user.membership.update!(status: "canceled")
    assert @user.reload.member?
    assert_includes WatchRunner.members, @user
    @user.membership.update!(crypto_until: 1.minute.ago)
    assert_not @user.reload.member?
    assert_not_includes WatchRunner.members, @user
  end

  test "pages in every language, with cryptocurrency alone" do
    sign_in
    order = order!
    pay(order, "finished")
    [ "", "/en", "/ja", "/ko", "/ru", "/es" ].each do |prefix|
      [ "membership", "terms", "privacy", "account", "membership/crypto/done?order=#{order.token}" ].each do |p|
        get "#{prefix}/#{p}"
        assert_response :success, p
        assert_no_match(/translation missing|translation_missing|%\{/i, response.body, p)
        assert_no_match(%r{membership/checkout}, response.body)
      end
      get "#{prefix}/membership"
      assert_includes response.body, "NOWPayments"
      assert_no_match(/Stripe'?s page|Stripe 的页面/, response.body)
    end
    get "/privacy"
    assert_includes response.body, "NOWPayments"
  end

  test "off, or without keys, nothing is sold; a broken service charges nobody" do
    sign_in
    @pay.down = true
    post "/membership/crypto", params: { interval: "month" }, headers: same_origin
    assert_response :service_unavailable
    @pay.down = false
    post "/membership/crypto", params: { interval: "week" }, headers: same_origin
    assert_redirected_to "/membership"
    Setting.update_all_from({}, clear: [ "billing.crypto_ipn_secret" ])
    post "/membership/crypto", params: { interval: "month" }, headers: same_origin
    assert_response :not_found
    [ "https://evil.example/x", "https://evilnowpayments.io/", "http://nowpayments.io/x", "javascript:1", nil ].each { |u| assert_raises(NowPaymentsClient::Error) { CryptoBilling.payment_page(u) } }
  end

  test "one reminder before the time runs out" do
    ActionMailer::Base.delivery_method = :test
    m = @user.create_membership!(crypto_until: 10.days.from_now)
    assert_equal 0, CryptoBilling.remind
    m.update!(crypto_until: 2.days.from_now)
    %w[zh en ja ko ru es].each do |l|
      @user.update!(locale: l)
      m.reload.update!(reminded_for: nil)
      assert_equal 1, CryptoBilling.remind(->(e) { flunk e })
      mail = ActionMailer::Base.deliveries.last
      assert_no_match(/translation missing|%\{/i, mail.subject + mail.html_part.decoded + mail.text_part.decoded)
    end
    assert_equal 0, CryptoBilling.remind
    m.update!(crypto_until: 2.days.from_now + 1.hour)
    assert_equal 1, CryptoBilling.remind, "after extending, for the new end"
  end

  test "deleting the account keeps the payment record without the person" do
    sign_in
    order = order!
    pay(order, "finished")
    late = CryptoOrder.create!(user: @user, interval: "month", price: 9, invoice_id: "77")
    delete "/account", headers: same_origin
    assert_not User.exists?(@user.id)
    assert_nil order.reload.user_id
    pay(late, "finished", id: 9)
    assert_response :ok
    assert late.reload.review
  end

  test "console: keys stay secret, the check warns when a month is too cheap" do
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
    get "/admin/api/billing"
    assert_no_match(/KEY1234|ipn-secret/, response.body)
    assert response.parsed_body["crypto_ready"]
    post "/admin/api/billing/crypto-check", as: :json
    assert_equal({ "coins" => 2, "minimum" => 9.5, "too_low" => true }, response.parsed_body)
    patch "/admin/api/settings/billing", params: { settings: { "billing.crypto_api_key" => "short" } }, as: :json
    assert_response :unprocessable_content
    delete "/admin/api/session", as: :json
    post "/admin/api/billing/crypto-check", as: :json
    assert_response :unauthorized
  end
end
