# What a setting may look like. Used by 系统设置 and by suggestions from an assistant (AgentChange).
module SettingsCheck
  module_function

  # The first problem found, in words for the console, or nil.
  def error(v)
    if (creds = v["analytics.ga_credentials"]).present?
      parsed = JSON.parse(creds) rescue nil
      return "服务账号密钥需要是 Google Cloud 下载的 JSON（包含 client_email 和 private_key）" unless parsed.is_a?(Hash) && parsed["client_email"].present? && parsed["private_key"].present?
    end
    return "GA4 衡量 ID 格式应为 G-XXXXXXX" if v["analytics.ga_measurement_id"].present? && v["analytics.ga_measurement_id"] !~ /\AG-[A-Z0-9]+\z/
    return "GTM 容器 ID 格式应为 GTM-XXXXXXX" if v["analytics.gtm_id"].present? && v["analytics.gtm_id"] !~ /\AGTM-[A-Z0-9]+\z/
    return "媒体资源 ID 只填数字" if v["analytics.ga_property_id"].present? && v["analytics.ga_property_id"] !~ /\A\d+\z/
    return "分享图需要是 https:// 开头的完整网址" if v["seo.og_image"].present? && v["seo.og_image"] !~ %r{\Ahttps://\S+\z}
    %w[x telegram].each do |k|
      h = v["site.#{k}"].to_s.strip.delete_prefix("@")
      return "账号名只能包含字母、数字和下划线" if h.present? && !h.match?(Setting::HANDLE)
    end
    { "monthly_day" => [ AutoUpdate::DAYS, "日期只能是 1 到 28 号" ], "weekly_day" => [ AutoUpdate::WEEKDAYS, "请选择星期几" ] }.each do |k, (range, message)|
      d = v["updates.#{k}"]
      return message if v.key?("updates.#{k}") && !(d.to_s.match?(/\A\d{1,2}\z/) && range.cover?(d.to_i))
    end
    return "发帖语言只能是网站的六种语言之一" if v.key?("social.locale") && !v["social.locale"].in?(Setting::LOCALES)
    return "频道填 @频道名，或以 -100 开头的数字 ID" if v["social.telegram_chat"].present? && v["social.telegram_chat"] !~ /\A(@[A-Za-z0-9_]{4,32}|-?\d{5,20})\z/
    return "机器人 Token 格式应为 数字:字母串（从 @BotFather 获得）" if v["social.telegram_bot_token"].present? && v["social.telegram_bot_token"] !~ /\A\d+:[\w-]{20,}\z/
    return "币种只能是 #{AdSlot::CURRENCIES.keys.join(" / ")}" if v.key?("ads.currency") && !v["ads.currency"].in?(AdSlot::CURRENCIES.keys)
    return "Stripe 密钥应以 sk_ 或 rk_ 开头（不是 pk_ 开头的公开密钥）" if v["billing.stripe_secret_key"].present? && v["billing.stripe_secret_key"].strip !~ /\A(sk|rk)_(test|live)_\w+\z/
    return "NOWPayments 密钥格式不对，应该是 xxxxxxx-xxxxxxx-xxxxxxx-xxxxxxx 这样的字符" if v["billing.crypto_api_key"].present? && v["billing.crypto_api_key"].strip !~ /\A[\w-]{20,80}\z/
    Billing::INTERVALS.each do |i|
      p = v["billing.price_#{i}"]
      return "价格只填整数（1 到 #{Billing::MAX_PRICE} 美元）" if v.key?("billing.price_#{i}") && !(p.to_s.match?(/\A\d{1,4}\z/) && p.to_i.between?(1, Billing::MAX_PRICE))
    end
    AdSlot::FORMATS.each_key do |slot|
      p = v["ads.price_#{slot}"].to_s.strip
      return "价格只填整数（1 到 #{AdSlot::MAX_PRICE}），留空表示联系获取报价" if p.present? && !(p.match?(/\A\d{1,7}\z/) && p.to_i.between?(1, AdSlot::MAX_PRICE))
    end
    %w[mail.from].each do |k|
      return "发件人格式：名称 <地址>，例如 RisingSites <report@risingsites.com>" if v.key?(k) && v[k].to_s !~ /\A[^<>]*<[^<>@\s]+@[^<>@\s]+>\z|\A[^<>@\s]+@[^<>@\s]+\z/
    end
    %w[mail.reply_to mail.notify_to].each do |k|
      return "邮箱格式不正确" if v[k].present? && !v[k].match?(URI::MailTo::EMAIL_REGEXP)
    end
    nil
  end
end
