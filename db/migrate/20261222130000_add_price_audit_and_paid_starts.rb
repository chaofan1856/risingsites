class AddPriceAuditAndPaidStarts < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :alert_emails, :boolean, null: false, default: true
    add_column :site_checks, :price_url, :string
    add_column :site_checks, :audit, :jsonb, null: false, default: {}
    add_column :memberships, :digest, :boolean, null: false, default: true
    add_column :memberships, :digest_sent_on, :date

    # What the payment radar last saw on a site's homepage (PaymentRadar).
    create_table :payment_checks do |t|
      t.references :site, null: false, index: { unique: true }, foreign_key: true
      t.boolean :free_before, null: false, default: false
      t.boolean :pending, null: false, default: false
      t.datetime :checked_at, index: true
    end

    create_table :paid_starts do |t|
      t.references :site, null: false, foreign_key: true
      t.string :providers, array: true, null: false, default: []
      t.datetime :created_at, null: false, index: true
    end
  end
end
