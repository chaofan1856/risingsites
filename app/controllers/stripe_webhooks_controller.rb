# Stripe tells us here when a plan starts, renews or ends. Only signed messages count.
class StripeWebhooksController < ActionController::API
  MAX_BYTES = 512.kilobytes

  def create
    return head(:content_too_large) if request.content_length.to_i > MAX_BYTES
    event = Billing.event(request.raw_post, request.headers["Stripe-Signature"]) or return head(:bad_request)
    Billing.handle(event)
    head :ok
  rescue StripeClient::Error => e
    Rails.error.report(e, handled: false)
    head :service_unavailable # Stripe sends it again later
  end
end
