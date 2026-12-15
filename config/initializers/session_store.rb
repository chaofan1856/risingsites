# Only the admin signs in. Its cookie is limited to /admin, so public pages never get or
# send a cookie (ApplicationController also skips the session there).
Rails.application.config.session_store :cookie_store,
  key: "_risingsites_admin", path: "/admin", same_site: :strict, secure: Rails.env.production?, httponly: true
