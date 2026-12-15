class ToolsController < ApplicationController
  # Each new name asks every registry (RDAP), so cap how fast one visitor can check names.
  rate_limit to: 60, within: 1.hour, only: :tld, name: "tld", with: -> { too_many_requests }
  rate_limit to: 60, within: 1.minute, only: :compare, name: "compare", with: -> { too_many_requests }
  MAX_COMPARE = 5

  def compare
    domains = parse_domains(params[:d])
    if params[:add].present?
      domains = (domains + parse_domains(params[:add])).uniq.first(MAX_COMPARE)
      return redirect_to(compare_path(d: domains.join(",").presence))
    end
    domains = domains.first(MAX_COMPARE)
    found = Site.visible.where(domain: domains).includes(:monthly_ranks).index_by(&:domain)
    @sites = domains.filter_map { |d| found[d] }
    @missing = domains - found.keys
    @month = DataMonth.current
    @full = @sites.size >= MAX_COMPARE
    @positions = @sites.to_h { |s| [s.id, s.board_positions] }
    @suggestions = Site.visible.order(:latest_rank).limit(200).pluck(:domain)
    @presets = presets if @sites.size < 2
    @quick_add = @full || @sites.empty? ? [] : @sites.first.similar(12).where.not(domain: domains).limit(6).pluck(:domain)
  end

  MAX_FOLLOW = 100

  # Followed sites live in the visitor's browser (localStorage "rs_follow"); the page
  # script puts them in ?d= so the list can be drawn here. Nothing is stored on the server.
  def following
    domains = parse_domains(params[:d]).first(MAX_FOLLOW)
    found = Site.visible.where(domain: domains).where.not(latest_rank: nil).includes(:monthly_ranks).index_by(&:domain)
    @sites = domains.filter_map { |d| found[d] }
    @sort = params[:sort].presence_in(%w[growth visits]) || "visits"
    @sites = @sort == "growth" ? @sites.sort_by { |s| -(s.growth_3m || -9) } : @sites.sort_by(&:latest_rank)
    @missing = domains - found.keys
    @month = DataMonth.current
    @asked = params.key?(:d)
  end

  EXAMPLE_NAMES = %w[risingsites feiwang launchpad nightowl pixelmint].freeze

  def tld
    @name = TldCheck.normalize(params[:name])
    @examples = EXAMPLE_NAMES
    return if @name.blank?
    check = TldCheck.new(@name)
    @results = check.results.index_by(&:tld)
    @variants = check.variants
    all = @results.values + @variants
    @listed = Site.visible.where(domain: all.map(&:domain)).index_by(&:domain)
    @counts = @results.values.group_by(&:status).transform_values(&:size)
  end

  private

  def parse_domains(raw)
    raw = raw.join(",") if raw.is_a?(Array)
    raw.to_s.downcase.split(/[\s,]+/).map { |d| d.sub(%r{\Ahttps?://}, "").sub(/\Awww\./, "").split("/").first }.compact_blank.uniq
  end

  # Ready-made comparisons for the empty page.
  def presets
    list = [
      [:trending, Site.trending.limit(3)],
      [:top, Site.top.limit(3)],
      [:newly_listed, Site.newly_listed.limit(3)]
    ]
    Site::CATEGORIES.first(3).each { |c| list << [c, Site.visible.where(category: c).order(:latest_rank).limit(3)] }
    list.map { |key, scope| [key, scope.includes(:monthly_ranks).to_a] }.select { |_, sites| sites.size >= 2 }
  end
end
