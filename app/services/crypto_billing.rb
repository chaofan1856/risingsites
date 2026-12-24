# Paying for the plan with cryptocurrency, through NOWPayments. Coins can't be charged again
# by themselves, so each payment buys a month or a year, added to what the person has.
module CryptoBilling
  Error = Class.new(StandardError)
  REUSE = 1.hour # the same page again for someone who comes back
  REMIND = 3.days
  POLL = 20.seconds

  # A number exactly as it was sent, so the signed text can be put together again.
  class RawNumber
    def self.try_convert(text) = new(text)
    def initialize(text) = @text = text
    def to_json(*) = @text
    def to_s = @text
  end

  module_function

  def configured? = %w[crypto_api_key crypto_ipn_secret].all? { |k| Setting.get("billing.#{k}").present? }
  def ready? = Setting.get("billing.on") && configured? && Setting.mail_ready? || false
  def sandbox? = Setting.get("billing.crypto_sandbox") || false
  def client = NowPaymentsClient.new

  # Not for someone whose card is charged regularly: they would pay twice.
  def open_to?(membership) = membership.nil? || !membership.renews?

  # The address of the payment page. The block gets the order and answers with our own addresses.
  def checkout_url(user, interval:, description:)
    raise Error, "unknown interval" unless interval.in?(Billing::INTERVALS)
    raise Error, "not for sale" unless ready?
    raise Error, "already renewing" unless open_to?(user.membership)
    Billing.close_open_checkout(user.membership) if user.membership && Billing.configured?
    raise Error, "already renewing" unless open_to?(user.membership)
    price = Billing.price(interval)
    old = CryptoOrder.where(user: user, interval: interval, price: price, sandbox: sandbox?, status: "new", created_at: REUSE.ago..).where.not(invoice_url: nil).order(:id).last
    return old.invoice_url if old
    order = CryptoOrder.create!(user: user, interval: interval, price: price, sandbox: sandbox?)
    data = client.invoice({ price_amount: price, price_currency: "usd", order_id: order.token, order_description: description }.merge(yield(order)))
    order.update!(invoice_id: data["id"].to_s, invoice_url: payment_page(data["invoice_url"]))
    order.invoice_url
  end

  def payment_page(url)
    host = URI.parse(url.to_s).then { |u| u.host if u.is_a?(URI::HTTPS) }
    return url if host == "nowpayments.io" || host&.end_with?(".nowpayments.io")
    raise NowPaymentsClient::Error, "NOWPayments: unexpected payment page"
  rescue URI::InvalidURIError
    raise NowPaymentsClient::Error, "NOWPayments: unexpected payment page"
  end

  # Checks a message's x-nowpayments-sig (HMAC of the JSON with sorted keys); returns it or nil.
  def message(body, signature)
    secret = Setting.get("billing.crypto_ipn_secret").presence or return
    data = JSON.parse(body, decimal_class: RawNumber)
    return unless data.is_a?(Hash)
    # Their example turns lists into objects while sorting in one language and not in another.
    good = [ false, true ].any? do |lists|
      ActiveSupport::SecurityUtils.secure_compare(OpenSSL::HMAC.hexdigest("SHA512", secret, JSON.generate(sorted(data, lists))), signature.to_s.downcase)
    end
    data if good
  rescue JSON::ParserError
    nil
  end

  def sorted(value, lists)
    case value
    when Hash then value.sort.to_h { |k, v| [ k, sorted(v, lists) ] }
    when Array then lists ? value.each_with_index.to_h { |v, i| [ i.to_s, sorted(v, lists) ] } : value.map { |v| sorted(v, lists) }
    else value
    end
  end

  def handle(message)
    return if message["payment_id"].blank? || message["order_id"].blank?
    order = CryptoOrder.find_by(token: message["order_id"].to_s, sandbox: sandbox?) or return
    # More money sent to an address already used: any amount counts as "finished", so it
    # opens nothing by itself.
    if message["parent_payment_id"].present?
      order.update!(review: true) if message["payment_status"].in?(%w[finished partially_paid])
      return
    end
    sync(order, message["payment_id"])
  end

  # Always asks NOWPayments for the payment's state, so messages that arrive late, twice or in
  # the wrong order do no harm.
  def sync(order, payment_id = order.payment_id)
    data = client.payment(payment_id)
    return unless data["order_id"].to_s == order.token && data["invoice_id"].to_s == order.invoice_id
    status = data["payment_status"].to_s
    if order.credited?
      if payment_id.to_s != order.payment_id
        order.update!(review: true) if status.in?(%w[finished partially_paid]) # paid twice
      elsif status == "refunded"
        order.update!(status: status, review: true)
      end
      return order
    end
    order.update!(payment_id: payment_id.to_s, status: status, coin: data["pay_currency"].to_s.first(30), paid: data["actually_paid"].to_s.first(40), checked_at: Time.current)
    return order unless status == "finished"
    if data["price_currency"].to_s.casecmp?("usd") && data["price_amount"].to_f >= order.price && order.user
      order.credit!
    else
      order.update!(review: true)
    end
    order
  end

  # Someone waiting on the "confirming" page: look again, but not at every refresh.
  def refresh(order)
    return if order.payment_id.nil? || order.credited? || (order.checked_at && order.checked_at > POLL.ago)
    sync(order)
  end

  # Hourly: payments whose message was missed.
  def catch_up(log = nil)
    return unless configured?
    CryptoOrder.waiting.where(sandbox: sandbox?).find_each do |o|
      sync(o)
    rescue NowPaymentsClient::Error => e
      log&.call("crypto order #{o.id}: #{e.message}")
    end
  end

  # One email before the time paid for runs out, since nothing renews by itself.
  def remind(log = nil)
    return 0 unless ready?
    sent = 0
    Membership.where(crypto_until: Time.current..REMIND.from_now).where("reminded_for IS NULL OR reminded_for <> crypto_until").includes(:user).find_each do |m|
      next if m.renews? || m.ends_at > m.crypto_until
      WatchMailer.ending(m.user, m.crypto_until).deliver_now
      m.update_columns(reminded_for: m.crypto_until)
      sent += 1
    rescue StandardError => e
      log&.call("reminder to user #{m.user_id}: #{e.class}: #{e.message.first(200)}")
    end
    sent
  end
end
