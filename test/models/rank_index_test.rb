require "test_helper"

class RankIndexTest < ActiveSupport::TestCase
  setup { build_world }

  test "category rank, category size and percentile match counting the rows" do
    Site.visible.find_each do |s|
      assert_equal Site.visible.where(category: s.category).where("latest_rank < ?", s.latest_rank).count + 1, s.category_rank, s.domain
      assert_equal Site.visible.where(category: s.category).count, s.category_total, s.domain
      expected = ((Site.visible.where("latest_rank > ?", s.latest_rank).count.to_f / Site.visible.count) * 100).round
      assert_equal expected, s.percentile, s.domain
    end
  end

  test "hidden sites are not counted" do
    site = Site.visible.where(category: Site.visible.group(:category).count.max_by(&:last).first).order(:latest_rank).last
    before = site.category_total
    Site.visible.where(category: site.category).where.not(id: site.id).first.update!(hidden: true)
    assert_equal before - 1, Site.find(site.id).category_total
  end
end
