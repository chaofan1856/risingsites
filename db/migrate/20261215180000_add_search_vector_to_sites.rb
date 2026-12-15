class AddSearchVectorToSites < ActiveRecord::Migration[8.1]
  # Words of a site's name and description, for finding similar sites. "simple" keeps every
  # language as-is (no stemming), since the descriptions come in dozens of languages.
  def change
    add_column :sites, :search_vector, :virtual, type: :tsvector, stored: true,
      as: "to_tsvector('simple'::regconfig, coalesce(name, '') || ' ' || coalesce(description, ''))"
    add_index :sites, :search_vector, using: :gin
  end
end
