class CreateSiteScans < ActiveRecord::Migration[8.1]
  # A watched site beyond its homepage: its sitemap (SitemapWatch) and the weekly check of its pages (SiteScanner).
  def change
    create_table :site_scans do |t|
      t.references :site, null: false, index: { unique: true }, foreign_key: true
      t.jsonb :maps, null: false, default: {}
      t.integer :map_pages
      t.datetime :maps_at
      t.jsonb :report, null: false, default: {}
      t.datetime :scanned_at
    end
  end
end
