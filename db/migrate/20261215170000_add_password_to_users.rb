class AddPasswordToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :password_digest, :string
    # Login links are gone; the column now throttles password reset emails.
    rename_column :users, :login_sent_at, :reset_sent_at
  end
end
