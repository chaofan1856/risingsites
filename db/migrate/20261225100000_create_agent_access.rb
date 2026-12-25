# Outside assistants (Grok) that may read the console and suggest changes, and what they suggested.
class CreateAgentAccess < ActiveRecord::Migration[8.1]
  def change
    create_table :agent_keys do |t|
      t.string :name, null: false
      t.string :kind, null: false # oauth: allowed on the consent page; key: made by hand
      t.string :token_digest, index: { unique: true }
      t.string :client_digest
      t.string :redirect_uri
      t.string :code_digest, index: { unique: true }
      t.string :code_challenge
      t.datetime :code_expires_at
      t.integer :refresh_gen, null: false, default: 0
      t.datetime :refreshed_at
      t.datetime :connected_at
      t.datetime :last_used_at
      t.datetime :expires_at
      t.datetime :revoked_at
      t.timestamps
    end
    create_table :agent_changes do |t|
      t.references :agent_key, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :target # article id, domain or path; empty for a new article and for settings
      t.jsonb :payload, null: false
      t.jsonb :before, null: false, default: {}
      t.text :reason
      t.string :status, null: false, default: "pending", index: true
      t.datetime :decided_at
      t.timestamps
    end
  end
end
