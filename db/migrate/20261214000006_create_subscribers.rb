class CreateSubscribers < ActiveRecord::Migration[8.1]
  def change
    # Monthly report by email. The address is the only personal data kept; links in the
    # emails are signed tokens (generates_token_for), so no secrets are stored here.
    create_table :subscribers do |t|
      t.string :email, null: false
      t.string :locale, null: false, default: "zh"
      t.datetime :confirmed_at
      t.datetime :unsubscribed_at
      t.datetime :confirm_sent_at
      t.date :last_sent_month   # the data month of the last report sent, so a rerun never sends twice
      t.timestamps
    end
    add_index :subscribers, :email, unique: true
  end
end
