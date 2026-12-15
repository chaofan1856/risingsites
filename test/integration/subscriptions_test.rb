require "test_helper"

class SubscriptionsTest < ActionDispatch::IntegrationTest
  setup { build_world }

  test "sign up, confirm by email link, then unsubscribe" do
    assert_emails 1 do
      post "/en/subscribe", params: { email: " Reader@Example.com " }, headers: same_origin
    end
    assert_redirected_to "/en/subscribe/sent"
    sub = Subscriber.find_by!(email: "reader@example.com")
    assert_equal "en", sub.locale
    assert_not sub.active?

    token = sub.generate_token_for(:confirm)
    get "/en/subscribe/confirm/#{token}"
    assert_response :success
    assert_not sub.reload.active?, "opening the link alone (mail scanners) does not confirm"
    post "/en/subscribe/confirm/#{token}", headers: same_origin
    assert sub.reload.active?

    post "/unsubscribe/#{sub.generate_token_for(:unsubscribe)}", params: { "List-Unsubscribe" => "One-Click" }
    assert_response :success
    assert_not sub.reload.active?
  end

  test "the same answer for a new or known address, and no second email right away" do
    post "/subscribe", params: { email: "a@example.com" }, headers: same_origin
    assert_emails 0 do
      post "/subscribe", params: { email: "a@example.com" }, headers: same_origin
    end
    assert_redirected_to "/subscribe/sent"
  end

  test "bad addresses and bots" do
    post "/subscribe", params: { email: "not-an-email" }, headers: same_origin
    assert_response :unprocessable_content
    post "/subscribe", params: { email: "bot@example.com", website: "http://spam" }, headers: same_origin
    assert_nil Subscriber.find_by(email: "bot@example.com")
  end

  test "posts from other sites are refused" do
    post "/subscribe", params: { email: "x@example.com" }, headers: { "Sec-Fetch-Site" => "cross-site" }
    assert_response :forbidden
    post "/subscribe", params: { email: "x@example.com" }
    assert_response :forbidden
  end
end
