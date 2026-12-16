# Where a free domain can be registered, for the domain check page.
# An affiliate link set in the admin (系统设置 → 推广链接) replaces the plain search link:
#   {domain} → the domain, e.g. https://example-registrar.com/search?d={domain}&ref=123
#   {url}    → the plain search link, URL-encoded, for networks like Impact that wrap a link
# Registrars with an affiliate link come first; without any, Namecheap and Porkbun show as before.
module Registrars
  LIST = {
    "namecheap" => ["Namecheap", "https://www.namecheap.com/domains/registration/results/?domain={domain}"],
    "porkbun"   => ["Porkbun", "https://porkbun.com/checkout/search?q={domain}"],
    "spaceship" => ["Spaceship", "https://www.spaceship.com/domain-search/?query={domain}"],
    "dynadot"   => ["Dynadot", "https://www.dynadot.com/domain/search?domain={domain}"],
    "godaddy"   => ["GoDaddy", "https://www.godaddy.com/domainsearch/find?domainToCheck={domain}"]
  }.freeze
  DEFAULTS = %w[namecheap porkbun].freeze
  SHOWN = 2
  DOMAIN = /\A(?=.{4,253}\z)[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+\z/
  TEMPLATE = %r{\Ahttps://[^\s<>"]+\z}

  module_function

  def affiliate(key) = Setting.get("affiliate.#{key}").presence
  def affiliate?(key) = affiliate(key).present?
  def any_affiliate? = LIST.keys.any? { |k| affiliate?(k) }
  def name(key) = LIST.fetch(key).first

  # The registrars shown next to a free domain, best first.
  def shown = (LIST.keys.select { |k| affiliate?(k) } + DEFAULTS).uniq.first(SHOWN)

  def valid_domain?(domain) = domain.to_s.match?(DOMAIN)

  # Where the visitor ends up for this registrar and domain.
  def url(key, domain)
    plain = LIST.fetch(key).last.sub("{domain}", domain)
    tpl = affiliate(key) or return plain
    tpl.gsub("{domain}", domain).gsub("{url}", CGI.escape(plain))
  end

  # An affiliate link the admin may save: https, and it has to say where the domain goes.
  def valid_template?(tpl) = tpl.match?(TEMPLATE) && (tpl.include?("{domain}") || tpl.include?("{url}"))
end
