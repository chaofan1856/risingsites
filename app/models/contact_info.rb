# Public contact channels shown on /contact, set in the admin (系统设置 → 网站信息).
module ContactInfo
  Channel = Struct.new(:key, :handle, :url, keyword_init: true)

  def self.channels
    {
      x: ->(h) { "https://x.com/#{h}" },
      telegram: ->(h) { "https://t.me/#{h}" }
    }.map do |key, url|
      handle = Setting.get("site.#{key}").to_s.strip.delete_prefix("@")
      handle = "" unless handle.match?(Setting::HANDLE)
      Channel.new(key: key, handle: handle.presence, url: (url.(handle) if handle.present?))
    end
  end
end
