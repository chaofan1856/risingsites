# /up for uptime monitors and load balancers. 200 "ok" when the app can reach its database
# and cache; 503 otherwise. ?detail=1 adds JSON a monitor can match on, including whether
# the monthly data is late (that alone doesn't make the site "down").
class HealthController < ActionController::Base

  def show
    db = check { ActiveRecord::Base.connection.select_value("SELECT 1") == 1 }
    cache = check { Rails.cache.write("health", 1, expires_in: 1.minute) != false }
    month = (DataMonth.current if db)
    # The list for a month is imported during the next one, so by February the newest
    # month should be December at least.
    stale = month.nil? || month < (Date.current << 2).beginning_of_month
    status = db && cache ? :ok : :service_unavailable
    response.headers["Cache-Control"] = "no-store"
    return render(plain: status == :ok ? "ok" : "down", status: status) unless params[:detail]
    render json: { status: status == :ok ? "ok" : "down", database: db, cache: cache,
                   data_month: month&.strftime("%Y-%m"), data_stale: stale }, status: status
  end

  private

  def check
    yield
  rescue StandardError => e
    Rails.logger.error("[health] #{e.class}: #{e.message}")
    false
  end
end
