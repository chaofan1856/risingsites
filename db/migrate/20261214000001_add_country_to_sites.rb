class AddCountryToSites < ActiveRecord::Migration[8.1]
  def change
    add_column :sites, :country, :string, limit: 3
    add_index :sites, :country
  end
end
