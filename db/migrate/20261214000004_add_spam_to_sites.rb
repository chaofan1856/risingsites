class AddSpamToSites < ActiveRecord::Migration[8.1]
  def change
    # Gambling and similar sites: their page still opens, but they stay off every board and list.
    add_column :sites, :spam, :boolean, null: false, default: false
  end
end
