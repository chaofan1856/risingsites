# A site's details changed by hand (the console) or by an agreed suggestion (AgentChange).
module SiteEdit
  module_function

  # => [tidy attributes, error or nil]
  def clean(attrs)
    attrs = attrs.to_h.with_indifferent_access
    attrs[:category] = nil if attrs.key?(:category) && !attrs[:category].in?(Site::CATEGORIES)
    attrs[:country] = attrs[:country].to_s.strip.upcase.presence if attrs.key?(:country)
    attrs[:name] = attrs[:name].to_s.strip.presence if attrs.key?(:name)
    attrs[:description] = attrs[:description].to_s.strip.presence if attrs.key?(:description)
    [ attrs, ("国家代码是两个字母，例如 CN、US" if attrs[:country] && attrs[:country] !~ /\A[A-Z]{2}\z/) ]
  end

  # Marks the site as checked, so later crawls keep what was set (reviewed_at nil: unlocked again).
  def apply!(site, attrs, reviewed_at: Time.current)
    refresh(site) do
      site.assign_attributes(attrs)
      site.reviewed_at = reviewed_at
      site.save!(validate: false)
    end
  end

  # A new name or description alone only needs new pages; the rest also needs new counts.
  def refresh(site)
    before = standing(site)
    yield
    standing(site) == before ? StatsCache.drop_pages : StatsCache.changed!
  end

  # What the counts and boards depend on.
  def standing(s) = [ visible?(s), s.board_ready?, s.category, s.country, s.payment_providers ]

  def visible?(s) = !s.adult && !s.spam && !s.hidden && s.listed && s.name.present? && s.latest_rank.present?
end
