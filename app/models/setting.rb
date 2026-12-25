# Settings edited in the admin (系统设置). Plain values live in `value` (jsonb); API keys and
# credentials in `secret`, encrypted at rest and never sent back to the browser.
# Each field may fall back to an environment variable, then to a default.
class Setting < ApplicationRecord
  encrypts :secret

  LOCALES = %w[zh en ja ko ru es].freeze

  # key => { group:, type: (:string, :bool, :locales, :secret), env:, default: }
  FIELDS = {
    # 网站信息
    "site.notice"           => { group: "site", type: :bool, default: true },
    "site.x"                => { group: "site", type: :string },
    "site.telegram"         => { group: "site", type: :string },

    # 邮件（Resend）
    "mail.resend_api_key"   => { group: "mail", type: :secret, env: "RESEND_API_KEY" },
    "mail.from"             => { group: "mail", type: :string, env: "MAIL_FROM", default: "RisingSites <report@risingsites.com>" },
    "mail.reply_to"         => { group: "mail", type: :string },
    "mail.notify_to"        => { group: "mail", type: :string, env: "NOTIFY_EMAIL" },

    # 社交推送（Telegram 频道、X 账号）
    "social.locale"         => { group: "social", type: :string, default: "zh" },
    "social.telegram_bot_token" => { group: "social", type: :secret, env: "TELEGRAM_BOT_TOKEN" },
    "social.telegram_chat"  => { group: "social", type: :string },
    "social.x_api_key"      => { group: "social", type: :secret, env: "X_API_KEY" },
    "social.x_api_secret"   => { group: "social", type: :secret, env: "X_API_SECRET" },
    "social.x_access_token" => { group: "social", type: :secret, env: "X_ACCESS_TOKEN" },
    "social.x_access_secret" => { group: "social", type: :secret, env: "X_ACCESS_SECRET" },

    # 自动更新（AutoUpdate；发邮件和发帖默认关闭）
    "updates.monthly_on"      => { group: "updates", type: :bool, default: true },
    "updates.monthly_day"     => { group: "updates", type: :string, env: "MONTHLY_DAY", default: "2" },
    "updates.monthly_publish" => { group: "updates", type: :bool, default: false },
    "updates.monthly_email"   => { group: "updates", type: :bool, default: false },
    "updates.monthly_social"  => { group: "updates", type: :bool, default: false },
    "updates.weekly_on"       => { group: "updates", type: :bool, default: true },
    "updates.weekly_day"      => { group: "updates", type: :string, default: "2" },
    "updates.weekly_social"   => { group: "updates", type: :bool, default: false },
    "updates.lists_on"        => { group: "updates", type: :bool, default: true },

    # SEO
    "seo.indexing"          => { group: "seo", type: :bool, default: false },
    "seo.titles"            => { group: "seo", type: :locales },
    "seo.descriptions"      => { group: "seo", type: :locales },
    "seo.og_image"          => { group: "seo", type: :string },
    "seo.google_verification" => { group: "seo", type: :string },
    "seo.bing_verification"   => { group: "seo", type: :string },
    "seo.baidu_verification"  => { group: "seo", type: :string },
    "seo.naver_verification"  => { group: "seo", type: :string },
    "seo.yandex_verification" => { group: "seo", type: :string },

    # 用户登录（Google 登录；邮箱登录链接用上面的 Resend）
    "login.google_client_id"     => { group: "login", type: :string, env: "GOOGLE_CLIENT_ID" },
    "login.google_client_secret" => { group: "login", type: :secret, env: "GOOGLE_CLIENT_SECRET" },

    # 访问统计（Google Analytics）
    "analytics.ga_measurement_id" => { group: "analytics", type: :string, env: "GA_MEASUREMENT_ID" },
    "analytics.gtm_id"            => { group: "analytics", type: :string, env: "GTM_ID" },
    "analytics.ga_property_id"    => { group: "analytics", type: :string },
    "analytics.ga_credentials"    => { group: "analytics", type: :secret },

    # 会员收费（Stripe 银行卡、NOWPayments 加密货币；网站变动提醒）
    "billing.on"                    => { group: "billing", type: :bool, default: false },
    "billing.show"                  => { group: "billing", type: :bool, default: true },
    "billing.price_month"           => { group: "billing", type: :string, default: "9" },
    "billing.price_year"            => { group: "billing", type: :string, default: "90" },
    "billing.stripe_secret_key"     => { group: "billing", type: :secret, env: "STRIPE_SECRET_KEY" },
    "billing.stripe_webhook_secret" => { group: "billing", type: :secret, env: "STRIPE_WEBHOOK_SECRET" },
    "billing.portal_id"             => { group: "billing", type: :string },
    "billing.crypto_api_key"        => { group: "billing", type: :secret, env: "NOWPAYMENTS_API_KEY" },
    "billing.crypto_ipn_secret"     => { group: "billing", type: :secret, env: "NOWPAYMENTS_IPN_SECRET" },
    "billing.crypto_sandbox"        => { group: "billing", type: :bool, default: false },

    # Grok 连接：提交的修改直接生效，不等确认（AgentChange）
    "agent.direct" => { group: "agent", type: :bool, default: true },

    # 广告价格（投放说明页公开显示；每个广告位每月的价格，留空显示“联系获取报价”）
    "ads.currency" => { group: "ads", type: :string, default: "USD" }
  }.merge(AdSlot::FORMATS.keys.to_h { |slot| ["ads.price_#{slot}", { group: "ads", type: :string }] }).freeze

  GROUPS = FIELDS.values.map { |f| f[:group] }.uniq.freeze
  HANDLE = /\A[A-Za-z0-9_]{1,32}\z/

  validates :key, inclusion: { in: FIELDS.keys }, uniqueness: true

  # All stored values, read once per request (Current is reset between requests).
  # When the database can't be reached (the case an alert email is most needed), fall back to
  # the environment variables and defaults, and try the database again next time.
  def self.values
    Current.settings ||= all.to_h { |s| [ s.key, s.secret? ? s.secret : s.value ] }
  rescue ActiveRecord::ConnectionNotEstablished, ActiveRecord::StatementInvalid => e
    Rails.logger.warn("[settings] database unavailable, using environment: #{e.class}")
    {}
  end

  def self.get(key)
    field = FIELDS.fetch(key)
    v = values[key]
    v = ENV[field[:env]].presence if v.blank? && v != false && field[:env]
    v.nil? ? field[:default] : v
  end

  # A per-language value (seo.titles…) for one locale, or nil.
  def self.localized(key, locale = I18n.locale) = get(key).to_h[locale.to_s].presence

  def self.secret?(key) = FIELDS.dig(key, :type) == :secret

  # One group as the admin sees it: secrets only as set / not set (and from which env var).
  def self.group_values(name)
    FIELDS.select { |_, f| f[:group] == name }.to_h do |key, f|
      if f[:type] == :secret
        stored = values[key].present?
        env = f[:env] && ENV[f[:env]].present? ? f[:env] : nil
        [ key, { set: stored || env.present?, from_env: (env unless stored) } ]
      else
        [ key, get(key) ]
      end
    end
  end

  # Blank secrets keep the stored one; pass clear: [keys] to remove secrets.
  def self.update_all_from(params, clear: [])
    transaction do
      params.each do |key, raw|
        field = FIELDS[key] or next
        record = find_or_initialize_by(key: key)
        if field[:type] == :secret
          next if raw.blank?
          record.secret = raw.to_s.strip
        else
          record.value = cast(field[:type], raw)
        end
        record.save!
      end
      where(key: Array(clear) & FIELDS.keys.select { |k| secret?(k) }).destroy_all
    end
    Current.settings = nil
  end

  def self.cast(type, raw)
    case type
    when :bool then ActiveModel::Type::Boolean.new.cast(raw) || false
    when :locales then (raw.respond_to?(:to_h) ? raw.to_h : {}).stringify_keys.slice(*LOCALES).transform_values { |v| v.to_s.strip }.compact_blank
    else raw.to_s.strip
    end
  end

  def self.mail_ready? = get("mail.resend_api_key").present? && get("mail.from").present?

  def secret? = self.class.secret?(key)
end
