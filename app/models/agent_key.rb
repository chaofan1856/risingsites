# One assistant's access to /mcp. It can read and suggest changes, never apply them (AgentChange).
#   oauth  allowed by the owner in the console (AgentOauthController): short access tokens and a
#          refresh token that changes on every use.
#   key    a fixed key made in the console, for tools that send one themselves. Only its digest is kept.
class AgentKey < ApplicationRecord
  CODE_TTL = 5.minutes
  ACCESS_TTL = 8.hours
  REFRESH_TTL = 90.days
  KEY_TTL = 1.year
  RETRY = 2.minutes # a refresh whose answer got lost may be repeated for this long
  PREFIX = "rsk_".freeze

  has_many :agent_changes, dependent: :restrict_with_error
  validates :name, presence: { message: "请填写名称" }, length: { maximum: 60, message: "名称最多 60 个字符" }
  validates :kind, inclusion: { in: %w[oauth key] }

  scope :connected, -> { where.not(connected_at: nil) }
  scope :usable, -> { connected.where(revoked_at: nil, expires_at: Time.current..) }

  class << self
    def digest(value) = Digest::SHA256.hexdigest(value.to_s)
    def verifier = Rails.application.message_verifier(:agent_access)

    # => [record, key]; the key is shown once.
    def make_key!(name)
      token = PREFIX + SecureRandom.hex(24)
      [ create!(name: name.to_s.strip, kind: "key", token_digest: digest(token), connected_at: Time.current, expires_at: KEY_TTL.from_now), token ]
    end

    # The owner said yes: => the one-time code the assistant swaps for tokens.
    def allow!(name:, client_id:, redirect_uri:, challenge:)
      where(connected_at: nil, code_expires_at: ..Time.current).delete_all
      code = SecureRandom.urlsafe_base64(32)
      create!(name: name, kind: "oauth", client_digest: digest(client_id), redirect_uri: redirect_uri, code_challenge: challenge,
              code_digest: digest(code), code_expires_at: CODE_TTL.from_now)
      code
    end

    # => the access record, or nil. A code works once, right or wrong.
    def redeem(code:, client_id:, redirect_uri:, code_verifier:)
      key = find_by(code_digest: digest(code)) if code.present?
      return unless key && where(id: key.id, code_digest: key.code_digest).update_all(code_digest: nil) == 1
      proof = Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier.to_s), padding: false)
      ok = key.code_expires_at.future? && key.client_digest == digest(client_id) && key.redirect_uri == redirect_uri &&
           ActiveSupport::SecurityUtils.secure_compare(proof, key.code_challenge)
      return unless ok
      key.reload.update!(connected_at: Time.current, refreshed_at: Time.current, expires_at: REFRESH_TTL.from_now)
      key
    end

    # Swaps a refresh token. An old one coming back later means a copy is about: the access ends.
    def renew(token:, client_id:)
      id, gen = verifier.verified(token.to_s, purpose: :refresh)
      key = usable.find_by(id: id, kind: "oauth", client_digest: digest(client_id)) if id
      key&.with_lock do
        next if key.revoked_at
        if gen == key.refresh_gen
          key.update!(refresh_gen: gen + 1, refreshed_at: Time.current, expires_at: REFRESH_TTL.from_now)
          key
        elsif gen == key.refresh_gen - 1 && key.refreshed_at > RETRY.ago
          key
        else
          key.update!(revoked_at: Time.current)
          nil
        end
      end
    end

    # The access behind an Authorization header, or nil.
    def authenticate(header)
      token = header.to_s[/\ABearer\s+(\S+)\z/i, 1] or return
      key = if token.start_with?(PREFIX)
        usable.find_by(token_digest: digest(token), kind: "key")
      elsif (id = verifier.verified(token, purpose: :access))
        usable.find_by(id: id, kind: "oauth")
      end
      key.update_columns(last_used_at: Time.current) if key && (key.last_used_at.nil? || key.last_used_at < 1.minute.ago)
      key
    end
  end

  def access_token = self.class.verifier.generate(id, purpose: :access, expires_in: ACCESS_TTL)
  def refresh_token = self.class.verifier.generate([ id, refresh_gen ], purpose: :refresh, expires_in: REFRESH_TTL)
  def revoke! = update!(revoked_at: Time.current)
end
