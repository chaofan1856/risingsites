require "net/http"

# Minimal Telegram Bot API client (https://core.telegram.org/bots/api): posts to the site's
# channel. The bot token comes from 后台 → 社交推送 (encrypted) or TELEGRAM_BOT_TOKEN.
class TelegramClient
  API = URI("https://api.telegram.org")
  Error = Class.new(StandardError)

  def initialize(token = Setting.get("social.telegram_bot_token"))
    raise Error, "还没有填写 Telegram 机器人 Token" if token.blank?
    @token = token
  end

  # Returns the message id.
  def send_message(chat, text, preview_url: nil)
    body = { chat_id: chat, text: text, parse_mode: "HTML" }
    body[:link_preview_options] = { url: preview_url, prefer_large_media: true } if preview_url
    call("sendMessage", body).fetch("message_id")
  end

  # Checks the token and that the bot may post in the channel, without posting anything.
  def check(chat)
    me = call("getMe")
    target = call("getChat", chat_id: chat)
    member = call("getChatMember", chat_id: chat, user_id: me["id"])
    can_post = member["status"] == "creator" || (member["status"] == "administrator" && member["can_post_messages"] != false)
    { bot: me["username"], chat: target["title"] || target["username"], username: target["username"], can_post: can_post }
  end

  private

  def call(method, body = {})
    req = Net::HTTP::Post.new("/bot#{@token}/#{method}", "Content-Type" => "application/json", "User-Agent" => "RisingSites/1.0")
    req.body = body.to_json
    res = Net::HTTP.start(API.host, API.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |http| http.request(req) }
    data = JSON.parse(res.body.presence || "{}")
    # The token is part of the address, so errors only carry Telegram's description.
    raise Error, "Telegram：#{data['description'] || res.code}" unless data["ok"]
    data["result"]
  rescue JSON::ParserError
    raise Error, "Telegram #{res.code}：返回内容无法识别"
  end
end
