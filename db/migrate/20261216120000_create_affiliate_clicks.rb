class CreateAffiliateClicks < ActiveRecord::Migration[8.1]
  def change
    # Clicks on registrar links from the domain check, one row per day and registrar.
    create_table :affiliate_clicks do |t|
      t.date :day, null: false
      t.string :registrar, null: false, limit: 24
      t.integer :clicks, null: false, default: 0
    end
    add_index :affiliate_clicks, %i[day registrar], unique: true
  end
end
