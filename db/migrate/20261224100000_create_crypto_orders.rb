# Plans paid for with cryptocurrency: one payment for a month or a year, nothing renews by itself.
class CreateCryptoOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :crypto_orders do |t|
      t.references :user, foreign_key: { on_delete: :nullify } # the record stays when the account goes
      t.string :token, null: false, index: { unique: true }
      t.string :interval, null: false
      t.integer :price, null: false # US dollars
      t.boolean :sandbox, null: false, default: false
      t.string :invoice_id, index: true
      t.string :invoice_url
      t.string :payment_id
      t.string :status, null: false, default: "new"
      t.string :coin
      t.string :paid
      t.boolean :review, null: false, default: false # money came in a way a person has to look at
      t.datetime :credited_at
      t.datetime :checked_at
      t.timestamps
    end
    add_column :memberships, :crypto_until, :datetime
    add_column :memberships, :reminded_for, :datetime
  end
end
