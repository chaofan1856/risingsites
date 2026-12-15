class ToolsController < ApplicationController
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
