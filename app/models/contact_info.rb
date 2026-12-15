# Public contact channels, read from config/contact.yml.
module ContactInfo
  Channel = Struct.new(:key, :handle, :url, keyword_init: true)

  def self.config
    @config = nil if Rails.env.development?
    @config ||= YAML.load_file(Rails.root.join("config/contact.yml")) || {}
  end

  def self.channels
    {
      x: ->(h) { "https://x.com/#{h}" },
      telegram: ->(h) { "https://t.me/#{h}" }
    }.map do |key, url|
      handle = config[key.to_s].to_s.strip.delete_prefix("@")
      handle = "" unless handle.match?(/\A[A-Za-z0-9_]{1,32}\z/)
      Channel.new(key: key, handle: handle.presence, url: (url.(handle) if handle.present?))
    end
  end
end
