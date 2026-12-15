# Every post the site made to its Telegram channel or X account: what was sent, where it
# ended up, or why it failed. Also keeps a month from being posted twice.
class CreateSocialPosts < ActiveRecord::Migration[8.1]
  def change
    create_table :social_posts do |t|
      t.string :channel, null: false   # telegram, x
      t.string :kind, null: false, default: "monthly"
      t.date :month, null: false
      t.string :locale, null: false
      t.text :body, null: false
      t.string :status, null: false    # sending, sent, failed
      t.string :external_id
      t.string :url
      t.text :error
      t.timestamps
    end
    add_index :social_posts, %i[channel kind month]
  end
end
