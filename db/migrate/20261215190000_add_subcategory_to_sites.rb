class AddSubcategoryToSites < ActiveRecord::Migration[8.1]
  def change
    add_column :sites, :subcategory, :string, limit: 24
    add_index :sites, %i[category subcategory]
  end
end
