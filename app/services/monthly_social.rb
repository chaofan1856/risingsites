# The monthly post on the site's Telegram channel and X account: fastest risers, newcomers
# and a link to the full report, in the language chosen in 后台 → 社交推送.
# Posted from the admin, or after the update when that is switched on (AutoUpdate).
# A month is posted once per channel unless asked again.
class MonthlySocial
  Error = Class.new(StandardError)
  X_LIMIT = 280
  X_URL_LENGTH = 23 # X counts every link, and every bare domain it turns into a link, as 23
  X_LINK = %r{https?://\S+|\b(?:[a-z0-9-]+\.)+[a-z]{2,24}\b}i

  attr_reader :report, :locale

  def self.ready?(channel)
    case channel.to_s
    when "telegram" then Setting.get("social.telegram_bot_token").present? && telegram_chat.present?
    when "x" then XClient.ready?
    else false
    end
  end

  # The channel to post in: its own setting, else the public handle from 网站信息.
  def self.telegram_chat
    chat = Setting.get("social.telegram_chat").to_s.strip
    return chat if chat.present?
    handle = Setting.get("site.telegram").to_s.strip.delete_prefix("@")
    "@#{handle}" if handle.match?(Setting::HANDLE)
  end

  # Length as X counts it: links and domains 23, CJK and emoji 2, Latin 1.
  def self.x_length(text)
    links = text.scan(X_LINK).size
    text.gsub(X_LINK, "").each_char.sum do |c|
      o = c.ord
      o <= 0x10FF || (0x2000..0x200D).cover?(o) || (0x2010..0x201F).cover?(o) || (0x2032..0x2037).cover?(o) ? 1 : 2
    end + links * X_URL_LENGTH
  end

  def initialize(report = nil, locale: Setting.get("social.locale"))
    @report = report || MonthlyReport.find(DataMonth.current.strftime("%Y-%m")) or raise Error, "还没有本月月报数据"
    @locale = locale.to_s.presence_in(Setting::LOCALES) || "zh"
  end

  def kind = "monthly"
  def month = report.month
  def posted?(channel) = SocialPost.sent.exists?(channel: channel, kind: kind, month: month)

  def telegram_text
    I18n.with_locale(locale) do
      stats = report.stats
      lines = [ "<b>#{esc t("social.tg_title", month: h.month_label(month))}</b>",
                esc(t("social.stats", sites: h.number_with_delimiter(stats[:sites]), up: h.number_with_delimiter(stats[:up]))), "" ]
      risers = report.risers(5)
      if risers.any?
        lines << "<b>#{esc t("social.risers")}</b>"
        risers.each_with_index do |e, i|
          lines << %(#{i + 1}. <a href="#{esc site_link(e.site.domain)}">#{esc e.site.domain}</a>  #{pct(e.growth)} · #{esc t("mail.per_month", n: h.compact_number(e.visits))})
        end
        lines << ""
      end
      newcomers = report.newcomers(3)
      if newcomers.any?
        lines << "<b>#{esc t("social.newcomers")}</b>"
        lines << newcomers.map { |e| %(<a href="#{esc site_link(e.site.domain)}">#{esc e.site.domain}</a>) }.join(" · ")
        lines << ""
      end
      lines << %(<a href="#{esc report_link}">#{esc t("social.read")}</a>)
      lines.join("\n")
    end
  end

  # One post within 280: as many risers as fit, then the report link.
  def x_text
    I18n.with_locale(locale) do
      head = x_head
      tail = "\n\n#{t("social.x_tail")} #{report_link}"
      items = []
      report.risers(5).each do |e|
        candidate = items + [ "#{e.site.domain} #{pct(e.growth)}" ]
        break if self.class.x_length(head + candidate.join(t("social.x_sep")) + tail) > X_LIMIT
        items = candidate
      end
      return x_plain + tail if items.empty?
      head + items.join(t("social.x_sep")) + tail
    end
  end

  def text_for(channel) = channel.to_s == "x" ? x_text : telegram_text

  # Posts to one channel and logs it. Returns the SocialPost (status sent or failed).
  def post(channel, again: false)
    channel = channel.to_s
    raise Error, "未知的渠道" unless channel.in?(SocialPost::CHANNELS)
    raise Error, "#{channel == "x" ? "X" : "Telegram"} 还没有设置好" unless self.class.ready?(channel)
    raise Error, "#{report.to_param} 已经发过了" if posted?(channel) && !again
    record = SocialPost.create!(channel: channel, kind: kind, month: month, locale: locale, body: text_for(channel), status: "sending")
    begin
      if channel == "x"
        id = XClient.new.post(record.body)
        record.update!(status: "sent", external_id: id, url: "https://x.com/i/web/status/#{id}")
      else
        chat = self.class.telegram_chat
        id = TelegramClient.new.send_message(chat, record.body, preview_url: report_link)
        record.update!(status: "sent", external_id: id.to_s, url: (chat.start_with?("@") ? "https://t.me/#{chat.delete_prefix("@")}/#{id}" : nil))
      end
    rescue TelegramClient::Error, XClient::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError, OpenSSL::SSL::SSLError, Errno::ECONNREFUSED => e
      record.update!(status: "failed", error: e.message)
    end
    record
  end

  private

  def x_head = t("social.x_head", month: h.month_label(month))
  def x_plain = t("social.x_plain", month: h.month_label(month))

  def t(...) = I18n.t(...)
  def h = ApplicationController.helpers
  def esc(s) = ERB::Util.html_escape(s.to_s)
  def pct(g) = g ? "#{g.negative? ? "−" : "+"}#{h.number_with_delimiter((g.abs * 100).round)}%" : "–"
  def url_options = Rails.application.config.action_mailer.default_url_options.to_h.merge(locale: (locale unless locale == "zh"))
  def routes = Rails.application.routes.url_helpers
  def report_link = routes.report_url(month: report.to_param, **url_options)
  def site_link(domain) = routes.site_url(id: domain, **url_options)
end
