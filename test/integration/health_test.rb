require "test_helper"

class HealthTest < ActionDispatch::IntegrationTest
  setup { build_world }

  test "up says ok and is never cached" do
    get "/up"
    assert_response :success
    assert_equal "ok", response.body
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "detail reports the data month and whether it is late" do
    travel_to Date.new(2026, 12, 20) do
      get "/up?detail=1"
      assert_equal({ "status" => "ok", "database" => true, "cache" => true, "data_month" => "2026-11", "data_stale" => false }, response.parsed_body)
    end
    travel_to Date.new(2027, 2, 2) do
      DataMonth.reset!
      get "/up?detail=1"
      assert_response :success, "late data is reported, but the site is still up"
      assert response.parsed_body["data_stale"]
    end
  end

  test "a database failure is a 503" do
    conn = ActiveRecord::Base.connection
    conn.define_singleton_method(:select_value) { |*| raise ActiveRecord::ConnectionNotEstablished }
    get "/up"
    assert_response :service_unavailable
    assert_equal "down", response.body
  ensure
    conn.singleton_class.remove_method(:select_value)
  end
end
