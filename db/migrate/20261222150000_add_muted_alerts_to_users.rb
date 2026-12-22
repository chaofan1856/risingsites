class AddMutedAlertsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :muted_alerts, :string, array: true, null: false, default: []
  end
end
