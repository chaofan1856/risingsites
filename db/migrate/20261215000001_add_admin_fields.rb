class AddAdminFields < ActiveRecord::Migration[8.1]
  def change
    # hidden: taken off every list by hand (a complaint, a mistake the rules miss).
    # reviewed_at: details set in the admin; crawls and reclassification leave them alone.
    add_column :sites, :hidden, :boolean, null: false, default: false
    add_column :sites, :reviewed_at, :datetime
    add_column :site_claims, :feedback_done_at, :datetime
  end
end
