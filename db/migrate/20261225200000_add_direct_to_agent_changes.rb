# Changes an assistant made without waiting for the owner, for the record in the console.
class AddDirectToAgentChanges < ActiveRecord::Migration[8.1]
  def change
    add_column :agent_changes, :direct, :boolean, null: false, default: false
  end
end
