class AddBoardApprovedToSites < ActiveRecord::Migration[8.1]
  def change
    # Approved in the console's review list: on the boards even without a description.
    add_column :sites, :board_approved, :boolean, null: false, default: false
  end
end
