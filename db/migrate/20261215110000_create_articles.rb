# Articles written in the admin (后台 → 文章), one row per language. Translations of the same
# article share a slug, so the language switcher can move between them.
class CreateArticles < ActiveRecord::Migration[8.1]
  def change
    create_table :articles do |t|
      t.string :locale, null: false
      t.string :slug, null: false
      t.string :title, null: false
      t.text :summary
      t.text :body, null: false
      t.string :cover_url
      t.datetime :published_at  # nil: draft; in the future: scheduled
      t.timestamps
    end
    add_index :articles, %i[locale slug], unique: true
    add_index :articles, %i[locale published_at]
  end
end
