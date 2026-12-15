class CreateAdminTables < ActiveRecord::Migration[8.1]
  def change
    # Settings edited in the admin: plain values in `value`, API keys encrypted in `secret`.
    create_table :settings do |t|
      t.string :key, null: false, index: { unique: true }
      t.jsonb :value
      t.text :secret
      t.timestamps
    end

    # Title, description or noindex for one page, by exact path.
    create_table :seo_pages do |t|
      t.string :path, null: false, index: { unique: true }
      t.string :title
      t.text :description
      t.boolean :noindex, null: false, default: false
      t.timestamps
    end

    # Ads sold directly; replaces config/ads.yml.
    create_table :ads do |t|
      t.string :slot, null: false, index: true
      t.string :advertiser, null: false
      t.jsonb :title, null: false, default: {}
      t.jsonb :body, null: false, default: {}
      t.string :url, null: false
      t.date :starts_on
      t.date :ends_on
      t.boolean :enabled, null: false, default: true
      t.string :note
      t.timestamps
    end

    # Every email the site sends, for the admin's mail log.
    create_table :email_messages do |t|
      t.string :kind
      t.string :to_address, null: false, index: true
      t.string :subject
      t.string :status, null: false, default: "sending"
      t.string :provider_id
      t.string :error
      t.timestamps
    end
    add_index :email_messages, :created_at
  end
end
