# Whole-page cache for pages that look the same to every visitor. Per-visitor bits (theme,
# follows, consent) stay in the browser, so one stored copy per address serves everyone who
# isn't signed in; signed-in visitors (rs_user cookie) always get a fresh page. Copies are dropped when the data month changes, when they expire,
# and whenever the admin saves anything (StatsCache.drop_pages).
#
#   cache_page :index, :show, params: %w[sort page]
#
# Only the query parameters named are part of the key; an address with any other parameter
# is rendered fresh and not stored, so made-up query strings can't fill the cache.
module PageCache
  extend ActiveSupport::Concern
  EXPIRES = 15.minutes
  # Browsers check back every time (a cheap 304 thanks to the ETag), so after a deploy no
  # one is left with a page pointing at old asset files. A CDN may keep a copy for 15
  # minutes: purge it after each deploy.
  CACHE_CONTROL = "public, max-age=0, must-revalidate, s-maxage=900".freeze
  PRIVATE = "private, no-store".freeze

  class_methods do
    def cache_page(*actions, params: [])
      around_action(only: actions) { |c, action| c.send(:serve_cached_page, params.map(&:to_s), &action) }
    end
  end

  private

  def serve_cached_page(allowed)
    query = request.query_parameters
    # No format check: crawlers often send "Accept: */*". Downloads have their own path
    # (/top.csv), and only HTML answers are stored.
    # Signed-in visitors see more than the stored copy has (see UserLogin).
    if cookies[User::COOKIE].present?
      yield
      return response.headers["Cache-Control"] = PRIVATE
    end
    unless request.get? && (query.keys - allowed).empty?
      return yield
    end
    key = ["page", Rails.configuration.x.code_stamp, StatsCache.pages_stamp, request.path, query.sort, DataMonth.current]
    if (body = Rails.cache.read(key))
      response.headers["Cache-Control"] = CACHE_CONTROL
      response.headers["Vary"] = "Cookie"
      response.headers["X-Page-Cache"] = "hit"
      return render(html: body.html_safe, layout: false)
    end
    yield
    return unless response.status == 200 && response.media_type == "text/html"
    Rails.cache.write(key, response.body, expires_in: EXPIRES)
    response.headers["Cache-Control"] = CACHE_CONTROL
    response.headers["Vary"] = "Cookie"
    response.headers["X-Page-Cache"] = "miss"
  end
end
