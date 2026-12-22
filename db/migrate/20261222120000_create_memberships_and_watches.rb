class CreateMembershipsAndWatches < ActiveRecord::Migration[8.1]
  def change
    create_table :memberships do |t|
      t.references :user, null: false, index: { unique: true }, foreign_key: true
      t.string :customer_id, index: { unique: true }
      t.string :subscription_id, index: { unique: true }
      t.string :checkout_id
      t.string :status
      t.string :interval
      t.datetime :paid_until
      t.boolean :cancels, null: false, default: false
      t.datetime :synced_at
      t.timestamps
    end

    create_table :watches do |t|
      t.references :user, null: false, index: false, foreign_key: true
      t.references :site, null: false, foreign_key: true
      t.bigint :last_change_id, null: false, default: 0
      t.timestamps
      t.index %i[user_id site_id], unique: true
    end

    # One row per watched site, however many people watch it.
    create_table :site_checks do |t|
      t.references :site, null: false, index: { unique: true }, foreign_key: true
      t.string :status
      t.jsonb :seen, null: false, default: {}
      t.jsonb :pending, null: false, default: {}
      t.integer :failures, null: false, default: 0
      t.datetime :down_since
      t.datetime :checked_at
      t.timestamps
    end

    create_table :site_changes do |t|
      t.references :site, null: false, foreign_key: true
      t.string :kind, null: false
      t.jsonb :details, null: false, default: {}
      t.datetime :created_at, null: false
    end
  end
end
