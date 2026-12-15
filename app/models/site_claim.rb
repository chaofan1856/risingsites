# A site owner's claim. The private link carries a random key; only its digest is stored,
# so a copy of the database can't be used to edit anyone's site.
class SiteClaim < ApplicationRecord
  PER_HOUR = 10          # new claims one visitor may start
  STALE_AFTER = 1.year   # proof is asked for again after this, in case the domain changed hands

  belongs_to :site

  def self.digest(key) = Digest::SHA256.hexdigest(key.to_s)

  def self.find_by_key(key)
    key.to_s.match?(/\A[A-Za-z0-9_-]{20,64}\z/) ? find_by(key_digest: digest(key)) : nil
  end

  # Returns [claim, key]; the key is shown to the owner once, inside their private link.
  def self.start(site)
    key = SecureRandom.urlsafe_base64(24)
    claim = create!(site: site, code: "rs-#{SecureRandom.hex(8)}", key_digest: digest(key))
    [claim, key]
  end

  def verified? = verified_at.present? && verified_at > STALE_AFTER.ago
  def file_name = "risingsites-#{code}.txt"
  def meta_tag = %(<meta name="risingsites-verification" content="#{code}">)
  def dns_record = "risingsites-verification=#{code}"
end
