# Demo data only: every domain and number here is made up so the pages
# can be previewed before the real monthly import exists.
rng = Random.new(42)
months = (0...18).map { |i| Date.new(2026, 11, 1) << (17 - i) }
last_month = months.last

first = %w[nova pixel loop forge mint zen craft orbit lumen quill swift tidy bright spark echo north cobalt maple ember drift atlas plume vivid relay kindle prism harbor sable tango juniper koi lark]
second = %w[ly hub flow kit base lab stack desk works grid nest wave dock path mind form note pilot cast board]
tlds = %w[com io ai app co dev]

descriptions = {
  "ai" => ["AI writing assistant for marketing teams", "Generate images from text prompts", "Chat with your documents", "AI meeting notes and summaries", "Turn videos into short clips with AI"],
  "dev" => ["Hosted Postgres with branching", "Uptime monitoring and status pages", "Feature flags for small teams", "API testing in the browser", "Deploy previews for every pull request"],
  "design" => ["Free icons and illustrations", "Design mockups in minutes", "Color palettes and gradients", "Font pairing tool", "Collaborative whiteboard for designers"],
  "productivity" => ["Simple to-do lists that sync", "Habit tracker with streaks", "Calendar scheduling links", "Team wiki and docs", "Focus timer and ambient sounds"],
  "finance" => ["Invoicing for freelancers", "Track subscriptions and bills", "Stock screener and charts", "Budget planner for couples", "Expense reports from receipts"],
  "ecommerce" => ["Storefronts for digital products", "Product reviews widget", "Dropshipping supplier catalog", "Price tracking alerts", "Print on demand marketplace"],
  "education" => ["Learn languages with flashcards", "Online coding courses", "Math practice for kids", "Exam prep question bank", "Interactive chemistry lessons"],
  "media" => ["Independent tech news", "Podcast discovery and charts", "Newsletter platform for writers", "Movie ratings and lists", "Daily world news briefing"],
  "social" => ["Forum for indie makers", "Q&A community for developers", "Share photos with friends", "Book club community", "Local events and meetups"],
  "games" => ["Daily word puzzle", "Browser strategy game", "Chess puzzles and lessons", "Retro arcade games online", "Trivia quiz battles"],
  "travel" => ["Cheap flight alerts", "Travel itinerary planner", "Remote work city guides", "Hostel booking and reviews", "Train routes across Europe"],
  "health" => ["Workout plans at home", "Meal planning and recipes", "Sleep tracking insights", "Meditation and breathing", "Running routes and pace coach"]
}
providers = ["Stripe", "Paddle", "Lemon Squeezy", "PayPal", "Gumroad"]

used = {}
make_domain = lambda do
  loop do
    d = "#{first.sample(random: rng)}#{second.sample(random: rng)}.#{tlds.sample(random: rng)}"
    next if used[d]
    used[d] = true
    return d
  end
end

# Each profile returns a rank for month index i (0..17), or nil before the site exists.
profiles = []
40.times { base = rng.rand(30..1_000); profiles << [:head, ->(i) { (base * (1 + 0.06 * Math.sin(i + base))).round }] }
190.times do
  base = 10**rng.rand(3.0..5.0)
  drift = rng.rand(-0.015..0.015)
  profiles << [:steady, ->(i) { (base * Math.exp(drift * i + 0.05 * Math.sin(i * 1.7 + base))).round }]
end
70.times do
  start = 10**rng.rand(4.0..5.0)
  rate = rng.rand(0.06..0.22)
  kick = rng.rand(6..16)
  profiles << [:rising, ->(i) { (start * Math.exp(-rate * [i - (17 - kick), 0].max)).round }]
end
40.times do
  start = 10**rng.rand(3.0..4.3)
  rate = rng.rand(0.04..0.12)
  profiles << [:declining, ->(i) { (start * Math.exp(rate * i)).round }]
end
45.times do
  born = rng.rand(14..17)
  start = rng.rand(40_000..99_000)
  rate = rng.rand(0.3..0.9)
  profiles << [:new, ->(i) { i < born ? nil : (start * Math.exp(-rate * (i - born))).round }]
end

MonthlyRank.delete_all
Site.delete_all

profiles.each do |kind, fn|
  category = Site::CATEGORIES.sample(random: rng)
  domain = make_domain.call
  ranks = months.each_with_index.filter_map do |m, i|
    r = fn.(i)
    next if r.nil?
    r = (r * rng.rand(0.96..1.04)).round.clamp(1, 100_000)
    [m, r]
  end
  registered = case kind
               when :new then last_month << rng.rand(1..10)
               when :rising then last_month << rng.rand(6..60)
               else last_month << rng.rand(36..300)
               end
  pays = kind == :head || rng.rand > 0.35 ? [] : providers.sample(rng.rand(1..2), random: rng)
  site = Site.create!(
    domain: domain,
    name: domain.split(".").first.capitalize,
    tld: domain.split(".").last,
    category: category,
    description: descriptions[category].sample(random: rng),
    registered_on: registered + rng.rand(0..27),
    first_seen_on: kind == :new ? ranks.first[0] : months.first,
    payment_providers: pays
  )
  rows = ranks.map { |m, r| { site_id: site.id, month: m, rank: r, visits: TrafficEstimate.visits(r) } }
  MonthlyRank.insert_all!(rows)
  latest = rows.last
  three_ago = rows.find { |row| row[:month] == (last_month << 3) }
  site.update!(
    latest_rank: latest[:rank],
    latest_visits: latest[:visits],
    growth_3m: three_ago ? (latest[:visits].to_f / three_ago[:visits] - 1).round(4) : nil
  )
end

puts "Seeded #{Site.count} demo sites and #{MonthlyRank.count} monthly rows."
