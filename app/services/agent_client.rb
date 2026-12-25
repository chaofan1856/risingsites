# An assistant that registered itself to ask for access (RFC 7591). Nothing is stored: the
# client_id is the registration, signed by us.
AgentClient = Data.define(:id, :name, :redirect_uris) do
  const_set(:KNOWN, /(\A|\.)(grok\.com|x\.ai)\z/)
  const_set(:LOCAL, %w[localhost 127.0.0.1 [::1]].freeze)

  class << self
    def verifier = Rails.application.message_verifier(:agent_client)

    # => client, or nil when the addresses are not acceptable.
    def register(name, uris)
      uris = Array(uris).first(10)
      return if uris.empty? || uris.any? { |u| !u.is_a?(String) || !good_address?(u) }
      name = name.to_s.gsub(/[[:cntrl:]]/, "").strip.first(60).presence || "MCP client"
      new(id: verifier.generate([ name, uris ], purpose: :client), name: name, redirect_uris: uris)
    end

    def find(id)
      name, uris = verifier.verified(id.to_s, purpose: :client)
      new(id: id, name: name, redirect_uris: uris) if name
    end

    # https anywhere, or a program on the person's own computer. No fragments, no logins in it.
    def good_address?(uri)
      u = URI.parse(uri)
      uri.length <= 500 && u.host.present? && u.fragment.nil? && u.userinfo.nil? && (u.scheme == "https" || (u.scheme == "http" && self::LOCAL.include?(u.host)))
    rescue URI::InvalidURIError
      false
    end

    def known_host?(host) = host.to_s.match?(self::KNOWN) || self::LOCAL.include?(host)
  end

  # Exactly as registered; programs on the own computer may use any port (RFC 8252).
  def allows?(uri)
    return false unless uri.is_a?(String) && self.class.good_address?(uri)
    return true if redirect_uris.include?(uri)
    u = URI.parse(uri)
    u.scheme == "http" && redirect_uris.any? { |r| r = URI.parse(r); r.scheme == "http" && [ r.host, r.path, r.query ] == [ u.host, u.path, u.query ] }
  end
end
