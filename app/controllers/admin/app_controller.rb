module Admin
  # Serves the React + Ant Design console. Every /admin page loads the same shell; the app signs
  # in through /admin/api/session and talks to /admin/api.
  class AppController < ActionController::Base
    def show
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      response.headers["Cache-Control"] = "no-store"
      render :show, layout: false
    end
  end
end
