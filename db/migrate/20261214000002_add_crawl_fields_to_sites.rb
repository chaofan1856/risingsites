class AddCrawlFieldsToSites < ActiveRecord::Migration[8.1]
  def change
    # false for domains with no public homepage (CDNs, DNS, APIs); they stay out of every list.
    add_column :sites, :listed, :boolean, null: false, default: true
    add_column :sites, :html_lang, :string, limit: 16
    add_column :sites, :crawled_at, :datetime
    add_index :sites, :listed
  end
end
