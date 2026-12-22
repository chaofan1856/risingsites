# One page of a board: which sites, in which order, and how many in all. Counting, filtering
# and sorting ~300k sites took 20-30 s on a cold page, and each of the six languages did it
# again, so the answer is worked out once (StatsCache) and shared.
module BoardPage
  PER_PAGE = 50
  LIMITS = { top: 100 }.freeze
  SORTS = {
    trending: %w[growth visits],
    yearly: %w[growth visits],
    newly_listed: %w[visits newest],
    top: %w[visits],
    monetized: %w[visits growth]
  }.freeze

  module_function

  def scope(key, sort:, category: nil, tld: nil, provider: nil)
    scope = Site.public_send(key).in_category(category)
    scope = scope.where(tld: tld) if tld
    scope = scope.where("? = ANY(payment_providers)", provider) if provider
    scope = scope.reorder(latest_rank: :asc) if sort == "visits" && key != :top
    scope = scope.reorder(first_seen_on: :desc, latest_rank: :asc) if sort == "newest"
    scope = scope.reorder(growth_3m: :desc) if sort == "growth" && key == :monetized
    scope = scope.reorder(growth_12m: :desc) if sort == "growth" && key == :yearly
    LIMITS[key] ? scope.limit(LIMITS[key]) : scope
  end

  # [total, ids of the page's sites]; a page past the end gives the last one.
  def fetch(key, sort:, category: nil, tld: nil, provider: nil, page: 1)
    StatsCache.fetch("board-page", key, category, tld, sort, provider, page, DataMonth.current) do
      list = scope(key, sort: sort, category: category, tld: tld, provider: provider)
      limit = LIMITS[key]
      total = limit ? [ list.count, limit ].min : list.count
      offset = (page.clamp(1, [ (total / PER_PAGE.to_f).ceil, 1 ].max) - 1) * PER_PAGE
      take = limit ? [ PER_PAGE, limit - offset ].min : PER_PAGE
      [ total, list.offset(offset).limit(take).pluck(:id) ]
    end
  end

  # The board's most common domain endings, for the filter.
  def tlds(key)
    StatsCache.fetch("board-tlds", key, DataMonth.current) do
      Site.public_send(key).unscope(:order, :limit).group(:tld).order(Arel.sql("count(*) desc")).limit(6).pluck(:tld)
    end
  end

  # The unfiltered first pages, which nearly every visitor opens.
  def warm
    SORTS.each do |key, sorts|
      tlds(key)
      sorts.each { |sort| fetch(key, sort: sort) }
    end
  end
end
