ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module RisingSitesTestData
  MONTHS = [Date.new(2026, 9, 1), Date.new(2026, 10, 1), Date.new(2026, 11, 1)].freeze

  # A small world: three months of ranks, 22 Japanese sites (enough for a country board),
  # a few US sites in other categories, and sites that must never show (adult, spam, hidden).
  def build_world
    DataMonth.reset!
    @jp = (1..22).map do |i|
      make_site("jp#{i}.example.jp", name: "JP #{i}", category: i.even? ? "dev" : "media", country: "JP", base_rank: 2_000 + i * 10, growth: i.odd? ? 1.5 : 0.8)
    end
    @github = make_site("github.com", name: "GitHub", category: "dev", country: "US", base_rank: 30, growth: 1.0, registered_on: Date.new(2007, 10, 9))
    @fresh = make_site("fresh-tool.ai", name: "Fresh Tool", category: "ai", country: "US", base_rank: 5_000, growth: 3.0,
                       months: MONTHS.last(1), registered_on: Date.new(2026, 6, 1), payment_providers: ["stripe"])
    @adult = make_site("adult.example", name: "Adult", category: "other", base_rank: 900, adult: true)
    @spam = make_site("spam.example", name: "Spam", category: "other", base_rank: 950, spam: true)
    @hidden = make_site("hidden.example", name: "Hidden", category: "dev", base_rank: 960, hidden: true)
    DataMonth.reset!
  end

  def make_site(domain, name:, category:, base_rank:, country: nil, growth: 1.0, months: MONTHS, registered_on: Date.new(2015, 1, 1), **attrs)
    site = Site.create!(domain: domain, name: name, tld: domain.split(".").last, category: category, country: country,
                        description: "#{name} description", registered_on: registered_on, first_seen_on: months.first,
                        crawled_at: Time.current, **attrs)
    months.each_with_index do |m, i|
      # Ranks improve when growth > 1: later months get a smaller number.
      rank = [(base_rank / (growth**i)).round, 1].max
      site.monthly_ranks.create!(month: m, rank: rank, visits: TrafficEstimate.visits(rank))
    end
    last = site.monthly_ranks.last
    first = site.monthly_ranks.first
    site.update_columns(latest_rank: last.rank, latest_visits: last.visits,
                        growth_3m: site.monthly_ranks.size > 1 ? last.visits.to_f / first.visits - 1 : nil)
    site
  end
end

class ActiveSupport::TestCase
  include RisingSitesTestData
  parallelize(workers: 1)
end

class ActionDispatch::IntegrationTest
  include RisingSitesTestData

  # Form posts must come from our own pages (see ApplicationController#same_origin_only).
  def same_origin = { "Sec-Fetch-Site" => "same-origin" }
end
