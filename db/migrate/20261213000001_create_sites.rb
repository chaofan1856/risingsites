class CreateSites < ActiveRecord::Migration[8.1]
  def change
    create_table :sites do |t|
      t.string :domain, null: false
      t.string :name
      t.string :tld, null: false
      t.string :category
      t.text :description
      t.date :registered_on
      t.date :first_seen_on
      t.string :payment_providers, array: true, default: [], null: false
      t.boolean :adult, default: false, null: false
      t.integer :latest_rank
      t.bigint :latest_visits
      t.float :growth_3m
      t.timestamps
    end
    add_index :sites, :domain, unique: true
    add_index :sites, :latest_rank
    add_index :sites, :growth_3m
    add_index :sites, :category

    create_table :monthly_ranks do |t|
      t.references :site, null: false, foreign_key: true
      t.date :month, null: false
      t.integer :rank, null: false
      t.bigint :visits, null: false
    end
    add_index :monthly_ranks, [:site_id, :month], unique: true
    add_index :monthly_ranks, :month
  end
end
