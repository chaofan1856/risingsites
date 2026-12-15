# (site_id, month) already serves every lookup by site; the single-column index only took space.
class DropRedundantMonthlyRanksSiteIndex < ActiveRecord::Migration[8.1]
  def change
    remove_index :monthly_ranks, :site_id, name: "index_monthly_ranks_on_site_id", if_exists: true
  end
end
