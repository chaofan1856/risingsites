class AddGrowth12mToSites < ActiveRecord::Migration[8.1]
  def up
    add_column :sites, :growth_12m, :float
    add_index :sites, :growth_12m
    # Fill it from the history already loaded (the import keeps it current from now on).
    latest = select_value("SELECT max(month) FROM monthly_ranks")
    return unless latest
    execute <<~SQL
      UPDATE sites s SET growth_12m = round((a.visits::numeric / b.visits - 1), 4)
      FROM monthly_ranks a JOIN monthly_ranks b ON b.site_id = a.site_id AND b.month = (DATE '#{latest}' - INTERVAL '12 months')::date
      WHERE a.month = DATE '#{latest}' AND a.site_id = s.id AND b.visits > 0
    SQL
  end

  def down
    remove_column :sites, :growth_12m
  end
end
