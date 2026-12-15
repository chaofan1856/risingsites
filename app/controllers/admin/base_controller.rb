# The admin, in Chinese only. Signed in with the browser's own password prompt (HTTP Basic),
# so it needs no session or cookie. Set ADMIN_PASSWORD on the server; without it the admin
# answers 404 (in development the password is "dev").
class Admin::BaseController < ApplicationController
  layout "admin"
  skip_around_action :switch_locale
  around_action { |_, action| I18n.with_locale(:zh, &action) }
  before_action :authenticate
  before_action { response.headers["X-Robots-Tag"] = "noindex, nofollow" }

  private

  def authenticate
    password = ENV["ADMIN_PASSWORD"].presence || ("dev" if Rails.env.development?)
    return head(:not_found) unless password
    authenticate_or_request_with_http_basic("RisingSites admin") do |user, pass|
      ActiveSupport::SecurityUtils.secure_compare(user, ENV.fetch("ADMIN_USER", "admin")) &
        ActiveSupport::SecurityUtils.secure_compare(pass, password)
    end
  end

  def default_url_options = {}
end
