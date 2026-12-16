# /go/namecheap?d=example.com → counts the click and sends the visitor to the registrar
# (with the affiliate link when one is set). Only known registrars and well-formed domains.
class OutboundController < ApplicationController
  BOTS = /bot|crawl|spider|slurp|preview|fetch|monitor|curl|wget|python|headless/i

  def register
    key = params[:registrar].to_s.presence_in(Registrars::LIST.keys)
    domain = params[:d].to_s.downcase.strip
    return head(:not_found) unless key && Registrars.valid_domain?(domain)
    AffiliateClick.record!(key) unless request.user_agent.to_s.match?(BOTS) || request.user_agent.blank?
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
    redirect_to Registrars.url(key, domain), allow_other_host: true, status: :found
  end
end
