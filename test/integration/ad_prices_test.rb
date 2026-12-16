require "test_helper"

# Public monthly ad prices: set in the admin, shown on the advertise page with each slot's bookings.
class AdPricesTest < ActionDispatch::IntegrationTest
  def admin
    post "/admin/api/session", params: { email: "admin", password: "admin" }, as: :json
  end

  def save(values)
    patch "/admin/api/settings/ads", params: { settings: values }, as: :json
  end

  test "no prices set: every slot is quoted on request" do
    get "/advertise"
    assert_response :success
    assert_select ".adv-price", AdSlot::FORMATS.size
    assert_select ".adv-price", text: "价格面议", count: AdSlot::FORMATS.size
    assert_includes response.body, I18n.t("adv.price", locale: :zh)
  end

  test "admin sets prices; the page shows them right away" do
    admin
    get "/advertise" # cached before the change
    save("ads.price_home_side" => "0")
    assert_response :unprocessable_content
    save("ads.price_home_side" => "12.5")
    assert_response :unprocessable_content
    save("ads.currency" => "BTC")
    assert_response :unprocessable_content

    save("ads.currency" => "USD", "ads.price_home_side" => "1500", "ads.price_site_side" => "300", "ads.price_tld_inline" => "")
    assert_response :success
    assert_equal "1500", response.parsed_body["ads.price_home_side"]

    get "/advertise"
    assert_select ".adv-price b", text: "$1,500"
    assert_select ".adv-price b", text: "$300"
    assert_select ".adv-price", text: /价格面议/, count: AdSlot::FORMATS.size - 2
    assert_includes response.body, I18n.t("adv.price_listed", currency: "USD", locale: :zh)

    save("ads.currency" => "CNY")
    get "/en/advertise"
    assert_select ".adv-price", text: "¥1,500 / month"
  end

  test "each slot says whether and until when it is booked" do
    today = Date.current
    Ad.create!(slot: "home_side", advertiser: "A", url: "https://a.example", title: { "zh" => "A" }, starts_on: today - 3, ends_on: today + 20)
    Ad.create!(slot: "home_side", advertiser: "B", url: "https://b.example", title: { "zh" => "B" }, starts_on: today + 21, ends_on: today + 50)
    Ad.create!(slot: "site_side", advertiser: "C", url: "https://c.example", title: { "zh" => "C" })
    Ad.create!(slot: "board_inline", advertiser: "D", url: "https://d.example", title: { "zh" => "D" }, starts_on: today + 5, ends_on: today + 30)
    Ad.create!(slot: "search_inline", advertiser: "E", url: "https://e.example", title: { "zh" => "E" }, enabled: false)

    assert_equal today + 50, AdSlot.booked_until(:home_side)
    assert_equal :open, AdSlot.booked_until(:site_side)
    assert_nil AdSlot.booked_until(:board_inline), "starts later: still free now"
    assert_nil AdSlot.booked_until(:search_inline), "switched off"

    get "/advertise"
    assert_select ".adv-state.booked", 2
    date = I18n.with_locale(:zh) { ApplicationController.helpers.long_date(today + 50) }
    assert_select ".adv-state.booked", text: "已订到 #{date}"
    assert_select ".adv-state.booked", text: "已有投放"
  end
end
