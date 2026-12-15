class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.string :email, null: false
      t.string :name
      t.string :avatar_url
      t.string :google_uid
      t.string :locale, null: false, default: "zh"
      t.integer :sign_in_count, null: false, default: 0
      t.datetime :last_sign_in_at
      t.datetime :login_sent_at
      t.datetime :signed_out_at
      t.timestamps
    end
    add_index :users, :email, unique: true
    add_index :users, :google_uid, unique: true
  end
end
