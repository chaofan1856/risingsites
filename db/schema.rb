# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_25_200000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "ads", force: :cascade do |t|
    t.string "slot", null: false
    t.string "advertiser", null: false
    t.jsonb "title", default: {}, null: false
    t.jsonb "body", default: {}, null: false
    t.string "url", null: false
    t.date "starts_on"
    t.date "ends_on"
    t.boolean "enabled", default: true, null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slot"], name: "index_ads_on_slot"
  end

  create_table "agent_changes", force: :cascade do |t|
    t.bigint "agent_key_id", null: false
    t.string "kind", null: false
    t.string "target"
    t.jsonb "payload", null: false
    t.jsonb "before", default: {}, null: false
    t.text "reason"
    t.string "status", default: "pending", null: false
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "direct", default: false, null: false
    t.index ["agent_key_id"], name: "index_agent_changes_on_agent_key_id"
    t.index ["status"], name: "index_agent_changes_on_status"
  end

  create_table "agent_keys", force: :cascade do |t|
    t.string "name", null: false
    t.string "kind", null: false
    t.string "token_digest"
    t.string "client_digest"
    t.string "redirect_uri"
    t.string "code_digest"
    t.string "code_challenge"
    t.datetime "code_expires_at"
    t.integer "refresh_gen", default: 0, null: false
    t.datetime "refreshed_at"
    t.datetime "connected_at"
    t.datetime "last_used_at"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code_digest"], name: "index_agent_keys_on_code_digest", unique: true
    t.index ["token_digest"], name: "index_agent_keys_on_token_digest", unique: true
  end

  create_table "articles", force: :cascade do |t|
    t.string "locale", null: false
    t.string "slug", null: false
    t.string "title", null: false
    t.text "summary"
    t.text "body", null: false
    t.string "cover_url"
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["locale", "published_at"], name: "index_articles_on_locale_and_published_at"
    t.index ["locale", "slug"], name: "index_articles_on_locale_and_slug", unique: true
  end

  create_table "crypto_orders", force: :cascade do |t|
    t.bigint "user_id"
    t.string "token", null: false
    t.string "interval", null: false
    t.integer "price", null: false
    t.boolean "sandbox", default: false, null: false
    t.string "invoice_id"
    t.string "invoice_url"
    t.string "payment_id"
    t.string "status", default: "new", null: false
    t.string "coin"
    t.string "paid"
    t.boolean "review", default: false, null: false
    t.datetime "credited_at"
    t.datetime "checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invoice_id"], name: "index_crypto_orders_on_invoice_id"
    t.index ["token"], name: "index_crypto_orders_on_token", unique: true
    t.index ["user_id"], name: "index_crypto_orders_on_user_id"
  end

  create_table "email_messages", force: :cascade do |t|
    t.string "kind"
    t.string "to_address", null: false
    t.string "subject"
    t.string "status", default: "sending", null: false
    t.string "provider_id"
    t.string "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_email_messages_on_created_at"
    t.index ["to_address"], name: "index_email_messages_on_to_address"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "customer_id"
    t.string "subscription_id"
    t.string "checkout_id"
    t.string "status"
    t.string "interval"
    t.datetime "paid_until"
    t.boolean "cancels", default: false, null: false
    t.datetime "synced_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "digest", default: true, null: false
    t.date "digest_sent_on"
    t.datetime "crypto_until"
    t.datetime "reminded_for"
    t.index ["customer_id"], name: "index_memberships_on_customer_id", unique: true
    t.index ["subscription_id"], name: "index_memberships_on_subscription_id", unique: true
    t.index ["user_id"], name: "index_memberships_on_user_id", unique: true
  end

  create_table "monthly_ranks", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.date "month", null: false
    t.integer "rank", null: false
    t.bigint "visits", null: false
    t.index ["month"], name: "index_monthly_ranks_on_month"
    t.index ["site_id", "month"], name: "index_monthly_ranks_on_site_id_and_month", unique: true
  end

  create_table "paid_starts", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.string "providers", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_paid_starts_on_created_at"
    t.index ["site_id"], name: "index_paid_starts_on_site_id"
  end

  create_table "payment_checks", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.boolean "free_before", default: false, null: false
    t.boolean "pending", default: false, null: false
    t.datetime "checked_at"
    t.index ["checked_at"], name: "index_payment_checks_on_checked_at"
    t.index ["site_id"], name: "index_payment_checks_on_site_id", unique: true
  end

  create_table "seo_pages", force: :cascade do |t|
    t.string "path", null: false
    t.string "title"
    t.text "description"
    t.boolean "noindex", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["path"], name: "index_seo_pages_on_path", unique: true
  end

  create_table "settings", force: :cascade do |t|
    t.string "key", null: false
    t.jsonb "value"
    t.text "secret"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_settings_on_key", unique: true
  end

  create_table "site_changes", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.string "kind", null: false
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["site_id"], name: "index_site_changes_on_site_id"
  end

  create_table "site_checks", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.string "status"
    t.jsonb "seen", default: {}, null: false
    t.jsonb "pending", default: {}, null: false
    t.integer "failures", default: 0, null: false
    t.datetime "down_since"
    t.datetime "checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "price_url"
    t.jsonb "audit", default: {}, null: false
    t.index ["site_id"], name: "index_site_checks_on_site_id", unique: true
  end

  create_table "site_claims", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.string "code", null: false
    t.string "key_digest", null: false
    t.string "verified_by"
    t.datetime "verified_at"
    t.text "feedback"
    t.datetime "feedback_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "feedback_done_at"
    t.index ["key_digest"], name: "index_site_claims_on_key_digest", unique: true
    t.index ["site_id"], name: "index_site_claims_on_site_id"
  end

  create_table "site_scans", force: :cascade do |t|
    t.bigint "site_id", null: false
    t.jsonb "maps", default: {}, null: false
    t.integer "map_pages"
    t.datetime "maps_at"
    t.jsonb "report", default: {}, null: false
    t.datetime "scanned_at"
    t.index ["site_id"], name: "index_site_scans_on_site_id", unique: true
  end

  create_table "sites", force: :cascade do |t|
    t.string "domain", null: false
    t.string "name"
    t.string "tld", null: false
    t.string "category"
    t.text "description"
    t.date "registered_on"
    t.date "first_seen_on"
    t.string "payment_providers", default: [], null: false, array: true
    t.boolean "adult", default: false, null: false
    t.integer "latest_rank"
    t.bigint "latest_visits"
    t.float "growth_3m"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "country", limit: 3
    t.boolean "listed", default: true, null: false
    t.string "html_lang", limit: 16
    t.datetime "crawled_at"
    t.boolean "spam", default: false, null: false
    t.datetime "claimed_at"
    t.boolean "hidden", default: false, null: false
    t.datetime "reviewed_at"
    t.boolean "board_approved", default: false, null: false
    t.float "growth_12m"
    t.virtual "search_vector", type: :tsvector, as: "to_tsvector('simple'::regconfig, (((COALESCE(name, ''::character varying))::text || ' '::text) || COALESCE(description, ''::text)))", stored: true
    t.string "subcategory", limit: 24
    t.index ["category", "subcategory"], name: "index_sites_on_category_and_subcategory"
    t.index ["category"], name: "index_sites_on_category"
    t.index ["country"], name: "index_sites_on_country"
    t.index ["description"], name: "index_sites_on_description_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["domain"], name: "index_sites_on_domain", unique: true
    t.index ["domain"], name: "index_sites_on_domain_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["growth_12m"], name: "index_sites_on_growth_12m"
    t.index ["growth_3m"], name: "index_sites_on_growth_3m"
    t.index ["latest_rank"], name: "index_sites_on_latest_rank"
    t.index ["listed"], name: "index_sites_on_listed"
    t.index ["name"], name: "index_sites_on_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["search_vector"], name: "index_sites_on_search_vector", using: :gin
  end

  create_table "social_posts", force: :cascade do |t|
    t.string "channel", null: false
    t.string "kind", default: "monthly", null: false
    t.date "month", null: false
    t.string "locale", null: false
    t.text "body", null: false
    t.string "status", null: false
    t.string "external_id"
    t.string "url"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel", "kind", "month"], name: "index_social_posts_on_channel_and_kind_and_month"
  end

  create_table "subscribers", force: :cascade do |t|
    t.string "email", null: false
    t.string "locale", default: "zh", null: false
    t.datetime "confirmed_at"
    t.datetime "unsubscribed_at"
    t.datetime "confirm_sent_at"
    t.date "last_sent_month"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_subscribers_on_email", unique: true
  end

  create_table "update_runs", force: :cascade do |t|
    t.string "kind", null: false
    t.date "period", null: false
    t.string "status", null: false
    t.boolean "manual", default: false, null: false
    t.string "message"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind", "period"], name: "index_update_runs_on_kind_and_period"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", null: false
    t.string "name"
    t.string "avatar_url"
    t.string "google_uid"
    t.string "locale", default: "zh", null: false
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "last_sign_in_at"
    t.datetime "reset_sent_at"
    t.datetime "signed_out_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "password_digest"
    t.boolean "alert_emails", default: true, null: false
    t.string "muted_alerts", default: [], null: false, array: true
    t.bigint "free_site_id"
    t.datetime "free_swapped_at"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["google_uid"], name: "index_users_on_google_uid", unique: true
  end

  create_table "watches", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "site_id", null: false
    t.bigint "last_change_id", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["site_id"], name: "index_watches_on_site_id"
    t.index ["user_id", "site_id"], name: "index_watches_on_user_id_and_site_id", unique: true
  end

  create_table "weekly_reports", force: :cascade do |t|
    t.date "week", null: false
    t.date "prev_week", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["week"], name: "index_weekly_reports_on_week", unique: true
  end

  add_foreign_key "agent_changes", "agent_keys"
  add_foreign_key "crypto_orders", "users", on_delete: :nullify
  add_foreign_key "memberships", "users"
  add_foreign_key "monthly_ranks", "sites"
  add_foreign_key "paid_starts", "sites"
  add_foreign_key "payment_checks", "sites"
  add_foreign_key "site_changes", "sites"
  add_foreign_key "site_checks", "sites"
  add_foreign_key "site_claims", "sites"
  add_foreign_key "site_scans", "sites"
  add_foreign_key "watches", "sites"
  add_foreign_key "watches", "users"
end
