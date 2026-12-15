# Search matches anywhere in domain, name and description (ILIKE '%q%'); with a million
# sites that needs trigram indexes.
class AddTrigramSearchToSites < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    enable_extension "pg_trgm"
    add_index :sites, :domain, using: :gin, opclass: :gin_trgm_ops, name: "index_sites_on_domain_trgm", algorithm: :concurrently
    add_index :sites, :name, using: :gin, opclass: :gin_trgm_ops, name: "index_sites_on_name_trgm", algorithm: :concurrently
    add_index :sites, :description, using: :gin, opclass: :gin_trgm_ops, name: "index_sites_on_description_trgm", algorithm: :concurrently
  end
end
