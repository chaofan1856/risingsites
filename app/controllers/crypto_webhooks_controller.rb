# NOWPayments tells us here how a payment is going. Only signed messages count.
class CryptoWebhooksController < ActionController::API
  MAX_BYTES = 64.kilobytes

  def create
    return head(:content_too_large) if request.content_length.to_i > MAX_BYTES
    message = CryptoBilling.message(request.raw_post, request.headers["x-nowpayments-sig"]) or return head(:bad_request)
    CryptoBilling.handle(message)
    head :ok
  rescue NowPaymentsClient::Error => e
    Rails.error.report(e, handled: false)
    head :service_unavailable
  end
end
