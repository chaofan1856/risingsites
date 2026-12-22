# Free accounts may change the site they watch once a week: which one it was last, and when it changed.
class AddFreeSwapToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :free_site_id, :bigint
    add_column :users, :free_swapped_at, :datetime
  end
end
