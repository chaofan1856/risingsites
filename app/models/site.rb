class Site < ApplicationRecord
  CATEGORIES = %w[ai dev design productivity finance ecommerce education books media social games travel food auto health jobs realestate gov business other].freeze

  has_many :monthly_ranks, -> { order(:month) }, dependent: :delete_all
  has_many :site_claims, dependent: :delete_all
  has_one :site_scan

  validates :domain, presence: true, uniqueness: true

  # What boards, categories, search and reports may show: a ranked, real website with a
  # name, that isn't adult or gambling. Any site's own page still opens.
  VISIBLE_SQL = "sites.adult = FALSE AND sites.spam = FALSE AND sites.hidden = FALSE AND sites.listed = TRUE AND sites.name IS NOT NULL AND sites.latest_rank IS NOT NULL".freeze
  scope :visible, -> { where(VISIBLE_SQL) }
  scope :in_category, ->(c) { c.present? && CATEGORIES.include?(c) ? where(category: c) : all }

  # Page titles that say nothing about the site (redirects, logins, bot checks, templates).
  JUNK_NAME = 'home ?page|home|index|main ?page|information|log ?in|sign ?in|untitled|document|verification|client challenge|dashboard|\\d{3}|redirect.*|loading.*|welcome( to .*)?|just a moment.*|attention required.*|access denied|(403 )?forbidden|(404 )?not found|error.*|%sitename%?|\{\{.*\}\}|scheduled maintenance|a quick browser check.*|site not found|shared ip|https?://.*'
  JUNK_NAME_RE = /\A(?:#{JUNK_NAME})\z/i
  # Fit for the growth, new and paying boards (and the monthly report and social posts made
  # from them): a real name plus a description or a known category. A site that shoots up
  # with nothing to show for itself waits in the console's review list instead; approving it
  # there (board_approved) or an owner's claim lets it in.
  # Whitespace Postgres's btrim and [[:space:]] miss (&nbsp;, zero-width and ideographic spaces).
  BLANKS = "' ' || chr(9) || chr(10) || chr(13) || chr(160) || chr(8203) || chr(12288)".freeze
  BOARD_READY_SQL = <<~SQL.squish.freeze
    (sites.board_approved OR sites.claimed_at IS NOT NULL OR (translate(sites.name, #{BLANKS}, '') <> '' AND btrim(sites.name) !~* '^(#{JUNK_NAME})$'
     AND (translate(COALESCE(sites.description, ''), #{BLANKS}, '') <> '' OR (sites.category <> 'other' AND lower(btrim(sites.name)) <> sites.domain))))
  SQL
  scope :board_ready, -> { where(BOARD_READY_SQL) }
  # Visible sites a board would show if they passed the check above.
  scope :needs_review, lambda {
    visible.where.not(BOARD_READY_SQL)
      .where("(sites.latest_rank > 1000 AND sites.growth_3m >= 0.5) OR sites.first_seen_on >= ? OR cardinality(sites.payment_providers) > 0", DataMonth.current << 2)
  }

  # Biggest 3-month gain, leaving out head sites whose percentages barely move.
  scope :trending, -> { visible.board_ready.where("latest_rank > ?", 1_000).where.not(growth_3m: nil).order(growth_3m: :desc) }
  # Biggest gain against the same month a year ago: steadier than 3 months, so short spikes fall away.
  scope :yearly, -> { visible.board_ready.where("latest_rank > ?", 1_000).where.not(growth_12m: nil).order(growth_12m: :desc) }
  # First seen in the list within 3 months and registered within a year.
  scope :newly_listed, lambda {
    m = DataMonth.current
    visible.board_ready.where("first_seen_on >= ?", m << 2).where("registered_on >= ?", m << 12).order(:latest_rank)
  }
  scope :top, -> { visible.order(:latest_rank) }
  scope :monetized, -> { visible.board_ready.where("cardinality(payment_providers) > 0").order(:latest_rank) }

  # Every domain in the latest ranked list (the top million), cached until the data changes.
  def self.ranked_count = StatsCache.fetch("ranked-count", DataMonth.current) { where.not(latest_rank: nil).count }

  def to_param = domain

  # Stores a HomepageCrawl::Result. Names, descriptions, countries and categories are only
  # filled in when empty, so hand-checked details are never overwritten.
  # keep_listed: hand-checked sites stay listed even when their homepage turns bots away.
  # Keep the finer topic in step when a category or description is edited by hand.
  before_save :refresh_subcategory, if: -> { will_save_change_to_category? || will_save_change_to_description? || will_save_change_to_name? }

  def refresh_subcategory
    self.subcategory = SiteClassifier.subcategory(category, [name, description].compact.join(" "))
  end

  def apply_crawl!(r, keep_listed: false)
    attrs = { crawled_at: Time.current, payment_providers: r.providers || [] }
    # An owner's own profile (claimed_at) and hand-checked sites keep what they say.
    keep_listed ||= claimed_at.present? || reviewed_at.present?
    attrs[:listed] = r.listed || (keep_listed && listed)
    attrs[:adult] = true if r.adult && !keep_listed
    attrs[:spam] = r.spam.present? && !keep_listed unless claimed_at || reviewed_at
    attrs[:html_lang] = r.lang if r.lang
    better_name = r.name.present? && !r.name.strip.match?(JUNK_NAME_RE)
    attrs[:name] = r.name if better_name && (name.blank? || (name.strip.match?(JUNK_NAME_RE) && !keep_listed))
    attrs[:description] = r.description if description.blank? && r.description.present?
    attrs[:country] = r.country if country.blank? && r.country.present?
    attrs[:category] = r.category if category.in?([nil, "other"]) && r.category.present? && !claimed_at && !reviewed_at
    attrs[:subcategory] = SiteClassifier.subcategory(attrs[:category] || category, [attrs[:name] || name, attrs[:description] || description].compact.join(" "))
    update_columns(attrs)
  end

  def display_name = name.presence || domain

  # How far to trust the rank-based visits estimate. Ranks agree across the public lists near
  # the top and wobble further down, so the likely range widens with rank; under three
  # months of history it drops one level. Returns nil for sites without a rank.
  CONFIDENCE = [[10_000, :high, 1.5], [100_000, :medium, 2.0], [Float::INFINITY, :low, 3.0]].freeze

  def estimate_confidence
    return unless latest_rank && latest_visits
    i = CONFIDENCE.index { |limit, _, _| latest_rank <= limit }
    months = monthly_ranks.size
    i = [i + 1, CONFIDENCE.size - 1].min if months < 3
    _, level, factor = CONFIDENCE[i]
    { level: level, dots: CONFIDENCE.size - i, low: (latest_visits / factor).round, high: (latest_visits * factor).round, months: months }
  end

  def board_ready?
    return true if board_approved || claimed_at
    n = name.to_s.gsub(/\A[[:space:]\u200b]+|[[:space:]\u200b]+\z/, "") # strip leaves &nbsp; alone
    n.present? && !n.match?(JUNK_NAME_RE) && (description.present? || (category != "other" && n.downcase != domain))
  end

  def new_site?
    first_seen_on && registered_on && first_seen_on >= (DataMonth.current << 2) && registered_on >= (DataMonth.current << 12)
  end

  def age_months
    return unless registered_on
    (DataMonth.current.year * 12 + DataMonth.current.month) - (registered_on.year * 12 + registered_on.month)
  end

  def rank_change_3m
    ranks = monthly_ranks.last(4)
    return if ranks.size < 4
    ranks.first.rank - ranks.last.rank
  end

  def visits_change_3m
    rows = monthly_ranks.to_a
    return if rows.empty?
    # A site that entered the list within 3 months gained all of its visits.
    rows.size < 4 ? rows.last.visits : rows.last.visits - rows[-4].visits
  end

  def similar(limit = 6) = SimilarSites.new(self).call(limit)

  # Percentage change in estimated visits over the last n months.
  def change_over(months)
    rows = monthly_ranks.to_a
    return if rows.size <= months
    (rows.last.visits.to_f / rows[-1 - months].visits - 1)
  end

  def category_rank
    return unless latest_rank && category
    @category_rank ||= RankIndex.category_rank(category, latest_rank)
  end

  def category_total
    @category_total ||= RankIndex.category_total(category)
  end

  # Share of tracked sites ranked below this one, 0..100.
  def percentile
    return if latest_rank.nil?
    RankIndex.percentile(latest_rank)
  end

  def peak_row = monthly_ranks.min_by(&:rank)

  def months_listed = monthly_ranks.size

  BOARD_SCOPES = { trending: -> { trending }, yearly: -> { yearly }, newly_listed: -> { newly_listed },
                   top: -> { top.limit(100) }, monetized: -> { monetized } }.freeze

  # Each board's order as {site id => place}, worked out once per data month: counting the
  # sites ahead of one site on every page view took half a second.
  def self.board_places(key)
    StatsCache.fetch("board-places", key, DataMonth.current) do
      BOARD_SCOPES.fetch(key).call.pluck(:id).each_with_index.to_h { |id, i| [id, i + 1] }
    end
  end

  # How many sites a scope holds this month. The same figure appears on the home and boards
  # pages in all six languages, so it is counted once per data month, not once per language.
  def self.cached_count(name, &scope)
    StatsCache.fetch("scope-count", name, DataMonth.current) { scope.call.count }
  end

  # {category => visible sites} and {category => id of its fastest riser}.
  def self.category_counts = StatsCache.fetch("category-counts", DataMonth.current) { visible.group(:category).count }

  def self.category_leader_ids
    StatsCache.fetch("category-leaders", DataMonth.current) do
      trending.unscope(:order).select("DISTINCT ON (category) sites.id, sites.category").order(:category, growth_3m: :desc).to_h { |s| [ s.category, s.id ] }
    end
  end

  # Where the site sits on each board this month, nil when it isn't on one.
  def board_positions = BOARD_SCOPES.keys.index_with { |key| Site.board_places(key)[id] }

  def neighbors(each_side = 2)
    above = Site.visible.where("latest_rank < ?", latest_rank).order(latest_rank: :desc).limit(each_side).to_a.reverse
    below = Site.visible.where("latest_rank > ?", latest_rank).order(:latest_rank).limit(each_side).to_a
    above + [self] + below
  end
end
