# The paid plan (会员): what it costs, whether it is for sale, and the talks with Stripe.
# It sells change alerts and health checks for chosen sites
# (WatchRunner) and a list of sites that just started taking payment (PaymentRadar), made from our own crawl only. The
# rankings are not part of it: some of their sources don't allow commercial use.
module Billing
  Error = Class.new(StandardError)
  INTERVALS = %w[month year].freeze
  CURRENCY = "usd".freeze
  MAX_WATCHES = 50
  FREE_WATCHES = 1 # a taste, for everyone with an account
  FREE_SWAP = 7 # days between changes of that site, so it can't be passed around to check many
  MAX_PRICE = 9999
  EVENTS = %w[checkout.session.completed customer.subscription.created customer.subscription.updated customer.subscription.deleted
              customer.subscription.paused customer.subscription.resumed].freeze
  SIGNATURE_AGE = 5.minutes
  LOCALES = { "zh" => "zh", "en" => "en", "ja" => "ja", "ko" => "ko", "ru" => "ru", "es" => "es" }.freeze

  module_function

  def configured? = %w[stripe_secret_key stripe_webhook_secret portal_id].all? { |k| Setting.get("billing.#{k}").present? }
  # Alerts are emails, so without a mail service there is nothing to sell.
  def card_ready? = Setting.get("billing.on") && configured? && Setting.mail_ready? || false
  # For sale, by card or with cryptocurrency.
  def ready? = card_ready? || CryptoBilling.ready?
  # Whether visitors see the plan: always while it is for sale, and before that as "coming soon".
  def shown? = ready? || Setting.get("billing.show") || false
  def test_mode? = Setting.get("billing.stripe_secret_key").to_s.match?(/\A(sk|rk)_test_/)

  def price(interval) = Setting.get("billing.price_#{interval}").to_i
  def price_text(interval) = "$#{ActiveSupport::NumberHelper.number_to_delimited(price(interval))}"
  def watch_limit(user) = user.member? ? MAX_WATCHES : FREE_WATCHES
  # The sites someone may look at now. After a plan ends the rest stay on the list, closed;
  # the same ones WatchRunner stops looking at.
  def open_watches(user) = user.watches.order(:id).limit(watch_limit(user))

  # The day a free account may change its site again; nil when it may now.
  def next_swap(user)
    day = user.free_swapped_at && user.free_swapped_at.utc.to_date + FREE_SWAP
    day if day && day > Time.now.utc.to_date && !user.member?
  end

  # Notes which site a free account has from now on. False when that is a change and it has
  # had this week's. The first site, and the same one again, are no change.
  def free_site!(user, site_id)
    return true if user.member? || user.free_site_id == site_id
    return false if user.free_site_id && next_swap(user)
    user.update!(free_swapped_at: (Time.current if user.free_site_id), free_site_id: site_id)
  end

  # What changed on these sites. Without the plan only since the site was added: what we
  # saw before that was seen for members.
  def changes(user, watches)
    return SiteChange.where(site_id: watches.map(&:site_id)) if user.member?
    watches.map { |w| SiteChange.where(site_id: w.site_id, created_at: w.created_at..) }.reduce(:or) || SiteChange.none
  end

  # How many percent a year costs less than twelve months.
  def yearly_saving = ((1 - price("year") / (price("month") * 12.0)) * 100).floor

  # The address of Stripe's payment page for this person.
  def checkout_url(user, interval:, success_url:, cancel_url:, locale:)
    raise Error, "unknown interval" unless interval.in?(INTERVALS)
    raise Error, "not for sale" unless card_ready?
    membership = Membership.create_or_find_by!(user: user)
    url = membership.with_lock do
      close_open_checkout(membership)
      next if membership.subscribed? || membership.active? # raising here would undo what was just picked up
      session = start_checkout(membership, {
        mode: "subscription", client_reference_id: user.id, success_url: success_url, cancel_url: cancel_url, locale: LOCALES.fetch(locale.to_s, "auto"),
        line_items: [ { quantity: 1, price_data: { currency: CURRENCY, unit_amount: price(interval) * 100, recurring: { interval: interval },
                                                  product_data: { name: I18n.t("member.product", locale: locale) } } } ],
        subscription_data: { metadata: { user_id: user.id } }
      })
      membership.update!(checkout_id: session["id"])
      session.fetch("url")
    end
    url or raise Error, "already a member"
  end

  # Known customers keep their record at Stripe; one it doesn't know (made with test keys,
  # before going live) starts over.
  def start_checkout(membership, params)
    who = membership.customer_id ? { customer: membership.customer_id } : { customer_email: membership.user.email }
    client.post("/checkout/sessions", params.merge(who))
  rescue StripeClient::Error => e
    raise unless e.missing? && membership.customer_id
    membership.update!(customer_id: nil, subscription_id: nil, status: nil)
    retry
  end

  # Back from the payment page: don't wait for the webhook to open the plan.
  def finish_checkout(user, session_id)
    return unless session_id.to_s.match?(/\Acs_[A-Za-z0-9_]+\z/)
    session = client.get("/checkout/sessions/#{session_id}")
    return unless session["client_reference_id"].to_s == user.id.to_s && session["subscription"].present?
    sync(session["subscription"], user: user)
  end

  # Stripe's page for changing the card, invoices and cancelling.
  def portal_url(membership, return_url:, locale:)
    client.post("/billing_portal/sessions", { customer: membership.customer_id, return_url: return_url, locale: LOCALES.fetch(locale.to_s, "auto"),
                                             configuration: Setting.get("billing.portal_id") }).fetch("url")
  end

  # Copies a subscription's state from Stripe. Always asks Stripe for the latest, so events
  # that arrive late, twice or in the wrong order do no harm.
  def sync(subscription_id, user: nil)
    sub = client.get("/subscriptions/#{subscription_id}")
    customer = sub["customer"].is_a?(Hash) ? sub["customer"]["id"] : sub["customer"]
    membership = Membership.find_by(subscription_id: sub["id"]) || Membership.find_by(customer_id: customer)
    unless membership
      user ||= User.find_by(id: sub.dig("metadata", "user_id"))
      return if user.nil? # not ours, or the account was deleted
      membership = Membership.create_or_find_by!(user: user)
    end
    membership.with_lock { membership.apply!(sub, customer) }
    membership
  end

  # Ends the plan now, for an account that is being deleted: no more charges.
  def cancel_now!(membership)
    close_open_checkout(membership)
    return unless membership.subscription_id && !membership.ended?
    client.delete("/subscriptions/#{membership.subscription_id}")
  rescue StripeClient::Error => e
    raise unless e.missing?
  end

  # Checks a webhook's Stripe-Signature header (HMAC of "time.body"); returns the event or nil.
  def event(payload, header)
    secret = Setting.get("billing.stripe_webhook_secret").presence or return
    parts = header.to_s.split(",").map { |p| p.split("=", 2) }
    time = parts.assoc("t")&.last.to_s
    return unless time.match?(/\A\d+\z/) && (Time.current.to_i - time.to_i).abs <= SIGNATURE_AGE
    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{time}.#{payload}")
    return unless parts.any? { |k, v| k == "v1" && ActiveSupport::SecurityUtils.secure_compare(v.to_s, expected) }
    JSON.parse(payload)
  rescue JSON::ParserError
    nil
  end

  def handle(event)
    return unless event["type"].in?(EVENTS)
    object = event.dig("data", "object") || {}
    id = object["object"] == "checkout.session" ? object["subscription"] : object["id"]
    sync(id) if id.present?
  end

  # 后台 → 会员收费 → 连接: makes the webhook and the "manage plan" page in the Stripe account,
  # so nothing has to be set up by hand there. Safe to run again.
  def connect!(webhook_url:, home_url:)
    client.get("/webhook_endpoints", { limit: 100 }).fetch("data", []).select { |e| e["url"] == webhook_url }
          .each { |e| client.delete("/webhook_endpoints/#{e["id"]}") } # its secret can't be read again
    hook = client.post("/webhook_endpoints", { url: webhook_url, enabled_events: EVENTS, api_version: StripeClient::VERSION, description: "RisingSites" })
    portal = client.post("/billing_portal/configurations", { default_return_url: home_url, features: {
      invoice_history: { enabled: true }, payment_method_update: { enabled: true },
      subscription_cancel: { enabled: true, mode: "at_period_end" } } })
    Setting.update_all_from({ "billing.stripe_webhook_secret" => hook.fetch("secret"), "billing.portal_id" => portal.fetch("id") })
  end

  # A payment page left open in another tab could charge twice: close it, or pick up its payment.
  def close_open_checkout(membership)
    return if membership.checkout_id.blank?
    session = client.get("/checkout/sessions/#{membership.checkout_id}")
    case session["status"]
    when "open" then client.post("/checkout/sessions/#{membership.checkout_id}/expire")
    when "complete"
      if session["subscription"].present? && session["subscription"] != membership.subscription_id
        sub = client.get("/subscriptions/#{session["subscription"]}")
        membership.apply!(sub, sub["customer"])
      end
    end
    membership.update!(checkout_id: nil)
  rescue StripeClient::Error => e
    raise unless e.missing?
    membership.update!(checkout_id: nil)
  end

  def client = StripeClient.new
end
