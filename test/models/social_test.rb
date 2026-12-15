require "test_helper"

class SocialTest < ActiveSupport::TestCase
  setup do
    build_world
    Setting.update_all_from({ "social.telegram_bot_token" => "123456:#{"a" * 30}", "social.telegram_chat" => "@rs_channel" })
  end

  # Swaps a client's .new for a fake during the block (Minitest 6 has no stub).
  def with_fake(klass, fake)
    klass.singleton_class.alias_method(:real_new, :new)
    klass.define_singleton_method(:new) { |*| fake }
    yield
  ensure
    klass.singleton_class.alias_method(:new, :real_new)
    klass.singleton_class.remove_method(:real_new)
  end

  test "the X signature matches the example in X's documentation" do
    params = { "include_entities" => "true", "status" => "Hello Ladies + Gentlemen, a signed OAuth request!",
               "oauth_consumer_key" => "xvz1evFS4wEEPTGEFPHBog", "oauth_nonce" => "kYjzVBB8Y0ZFabxSWbWovY3uYSQ2pTgmZeNu2VS4cg",
               "oauth_signature_method" => "HMAC-SHA1", "oauth_timestamp" => "1318622958",
               "oauth_token" => "370773112-GmHxMAgYyLbNEtIKZeRNFsMKPR9EyMZeS9weJAEb", "oauth_version" => "1.0" }
    assert_equal "hCtSmYh+iHYCEqBWrE7C7hYmtUk=",
                 XClient.signature("POST", "https://api.twitter.com/1.1/statuses/update.json", params,
                                   "kAcSOqF21Fu85e7zjz7ZN2U4ZRhfV3WpwPAoE3Z7kBw", "LswwdoUaIvS8ltyTt5jkRh4J50vUPVVHtR2YPi5kE")
  end

  test "post length is counted the way X counts it" do
    assert_equal 5, MonthlySocial.x_length("hello")
    assert_equal 4, MonthlySocial.x_length("飞网")
    assert_equal 23 + 1 + 23, MonthlySocial.x_length("github.com https://example.com/a/very/long/path")
  end

  test "posts are written in the chosen language and fit on X" do
    zh = MonthlySocial.new
    assert_includes zh.telegram_text, "飞网月报"
    assert_includes zh.telegram_text, %(<a href="http://example.com/sites/fresh-tool.ai">fresh-tool.ai</a>)
    assert_includes zh.telegram_text, %(<a href="http://example.com/monthly/#{zh.report.to_param}">)
    assert_operator MonthlySocial.x_length(zh.x_text), :<=, 280
    en = MonthlySocial.new(locale: "en")
    assert_includes en.x_text, "RisingSites"
    assert_includes en.x_text, "http://example.com/en/monthly/"
  end

  test "the X post lists the risers that fit" do
    social = MonthlySocial.new
    entry = MonthlyReport::Entry.new(site: @github, rank: 50, visits: 1_000, prev_rank: 60, prev_visits: 500)
    social.report.define_singleton_method(:risers) { |_n = 10| [ entry ] * 20 }
    text = social.x_text
    assert_includes text, "涨得最快：github.com +100%、github.com +100%"
    assert_operator MonthlySocial.x_length(text), :<=, 280
  end

  test "a month is posted once per channel, and failures are logged" do
    social = MonthlySocial.new
    sent = []
    fake = Object.new
    fake.define_singleton_method(:send_message) { |chat, text, **| sent << [ chat, text ]; 42 }
    with_fake(TelegramClient, fake) do
      post = social.post(:telegram)
      assert_equal "sent", post.status
      assert_equal "https://t.me/rs_channel/42", post.url
      assert_equal "@rs_channel", sent.first.first
      error = assert_raises(MonthlySocial::Error) { social.post(:telegram) }
      assert_match "已经发过了", error.message
      assert_equal "sent", social.post(:telegram, again: true).status
    end

    broken = Object.new
    broken.define_singleton_method(:post) { |_| raise XClient::Error, "X 401：Unauthorized" }
    Setting.update_all_from(XClient::KEYS.to_h { |k| [ "social.#{k}", "k" ] })
    with_fake(XClient, broken) do
      post = social.post(:x)
      assert_equal "failed", post.status
      assert_equal "X 401：Unauthorized", post.error
    end
    assert_not social.posted?(:x)
  end

  test "channels that are not set up are refused" do
    Setting.where(key: %w[social.telegram_bot_token]).destroy_all
    Current.settings = nil
    assert_not MonthlySocial.ready?(:telegram)
    assert_not MonthlySocial.ready?(:x)
    assert_raises(MonthlySocial::Error) { MonthlySocial.new.post(:telegram) }
  end
end
