module Admin
  # Serves the React + Ant Design console. Every /admin page loads the same shell; the app signs
  # in through /admin/api/session and talks to /admin/api.
  class AppController < ActionController::Base
    def show
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      response.headers["Cache-Control"] = "no-store"
      render :show, layout: false
    end

    # The consent page for an assistant (AgentAuthorize.jsx). People arrive from the assistant's
    # site, and the browser then holds back the console's strict cookie; opening the page once more
    # from here sends it, so whoever is signed in doesn't have to sign in again.
    def authorize
      return show unless request.headers["Sec-Fetch-Site"] == "cross-site"
      request.session_options[:skip] = true
      response.headers["Cache-Control"] = "no-store"
      render html: helpers.tag.meta("http-equiv": "refresh", content: "0;url=#{request.fullpath}")
    end
  end
end
