class CreateSiteClaims < ActiveRecord::Migration[8.1]
  def change
    # An owner proves a site is theirs, then edits it through a private link. There are no
    # accounts: the link's secret is the only credential, and only its SHA-256 is stored.
    create_table :site_claims do |t|
      t.references :site, null: false, foreign_key: true
      t.string :code, null: false          # what goes in the file, meta tag or DNS record
      t.string :key_digest, null: false    # SHA-256 of the secret in the private link
      t.string :verified_by                # file, meta or dns
      t.datetime :verified_at
      t.text :feedback                     # "the figures look wrong" notes for us to read
      t.datetime :feedback_at
      t.timestamps
    end
    add_index :site_claims, :key_digest, unique: true
    # Set once an owner has edited the profile: crawls and reclassification then leave it alone.
    add_column :sites, :claimed_at, :datetime
  end
end
