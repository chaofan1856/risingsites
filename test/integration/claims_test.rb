require "test_helper"

class ClaimsTest < ActionDispatch::IntegrationTest
  setup { build_world }

  def start_claim
    post "/sites/github.com/claim", headers: same_origin
    key = response.location[%r{/claims/([^?]+)}, 1]
    assert key, "redirected to the private link"
    [SiteClaim.find_by_key(key), key]
  end

  test "an owner can edit their site only after proving it" do
    claim, key = start_claim
    get "/claims/#{key}"
    assert_response :success
    assert_includes response.body, claim.code

    patch "/claims/#{key}", params: { site: { name: "Hacked" } }, headers: same_origin
    assert_not_equal "Hacked", @github.reload.name, "unverified claims can't edit"

    claim.update!(verified_by: "file", verified_at: Time.current)
    patch "/claims/#{key}", params: { site: { name: " GitHub Inc ", category: "not-a-category", country: "US" } }, headers: same_origin
    @github.reload
    assert_equal "GitHub Inc", @github.name
    assert_equal "dev", @github.category, "unknown categories are ignored"
    assert @github.claimed_at
  end

  test "feedback goes back on the admin's list and emails the owner address when set" do
    claim, key = start_claim
    claim.update!(verified_by: "file", verified_at: Time.current, feedback_done_at: 1.day.ago)
    Setting.update_all_from({ "mail.notify_to" => "owner@example.com" })
    assert_enqueued_emails 1 do
      post "/claims/#{key}/feedback", params: { feedback: "Numbers look low" }, headers: same_origin
    end
    claim.reload
    assert_equal "Numbers look low", claim.feedback
    assert_nil claim.feedback_done_at
  end

  test "only the digest of the key is stored, and wrong keys find nothing" do
    claim, key = start_claim
    assert_not_equal key, claim.key_digest
    assert_nil SiteClaim.find_by_key("x" * 32)
    assert_nil SiteClaim.find_by_key("../../etc")
    get "/claims/#{"x" * 32}"
    assert_response :not_found
  end
end
