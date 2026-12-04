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

ActiveRecord::Schema[8.1].define(version: 2026_12_04_200000) do
  create_table "api_tokens", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.datetime "last_used_at"
    t.string "web_code_digest"
    t.datetime "web_code_expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
    t.index ["web_code_digest"], name: "index_api_tokens_on_web_code_digest", unique: true
  end

  create_table "daily_checks", force: :cascade do |t|
    t.integer "user_id", null: false
    t.date "date", null: false
    t.string "sleep"
    t.string "stress"
    t.boolean "skipped_meal", default: false, null: false
    t.string "caffeine"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "lower(hex(randomblob(16)))" }, null: false
    t.index ["user_id", "date"], name: "index_daily_checks_on_user_id_and_date", unique: true
    t.index ["user_id"], name: "index_daily_checks_on_user_id"
    t.index ["uuid"], name: "index_daily_checks_on_uuid", unique: true
  end

  create_table "deletions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "record_type", null: false
    t.string "uuid", null: false
    t.datetime "deleted_at", null: false
    t.index ["user_id", "deleted_at"], name: "index_deletions_on_user_id_and_deleted_at"
  end

  create_table "episode_triggers", force: :cascade do |t|
    t.integer "episode_id", null: false
    t.integer "trigger_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["episode_id", "trigger_id"], name: "index_episode_triggers_on_episode_id_and_trigger_id", unique: true
    t.index ["episode_id"], name: "index_episode_triggers_on_episode_id"
    t.index ["trigger_id"], name: "index_episode_triggers_on_trigger_id"
  end

  create_table "episodes", force: :cascade do |t|
    t.integer "user_id", null: false
    t.date "occurred_on", null: false
    t.time "started_time"
    t.integer "duration_minutes"
    t.boolean "aura", default: false, null: false
    t.string "pain_kind"
    t.integer "intensity"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "ongoing", default: false, null: false
    t.string "nausea"
    t.datetime "ongoing_checked_at"
    t.string "uuid", default: -> { "lower(hex(randomblob(16)))" }, null: false
    t.index ["user_id", "occurred_on"], name: "index_episodes_on_user_id_and_occurred_on"
    t.index ["user_id", "ongoing"], name: "index_episodes_on_user_id_and_ongoing"
    t.index ["user_id"], name: "index_episodes_on_user_id"
    t.index ["uuid"], name: "index_episodes_on_uuid", unique: true
    t.check_constraint "aura = 1 OR pain_kind IS NOT NULL", name: "episodes_aura_or_pain"
    t.check_constraint "intensity IS NULL OR (intensity >= 1 AND intensity <= 10)", name: "episodes_intensity_range"
    t.check_constraint "nausea IS NULL OR nausea IN ('none', 'nausea', 'vomiting')", name: "episodes_nausea_values"
  end

  create_table "medication_intakes", force: :cascade do |t|
    t.integer "episode_id", null: false
    t.integer "medication_id", null: false
    t.string "dose"
    t.time "taken_time"
    t.string "effect"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "lower(hex(randomblob(16)))" }, null: false
    t.integer "taken_day_offset"
    t.index ["episode_id"], name: "index_medication_intakes_on_episode_id"
    t.index ["medication_id"], name: "index_medication_intakes_on_medication_id"
    t.index ["uuid"], name: "index_medication_intakes_on_uuid", unique: true
  end

  create_table "medications", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.string "kind", default: "acute", null: false
    t.string "default_dose"
    t.datetime "archived_at"
    t.index ["user_id", "archived_at"], name: "index_medications_on_user_id_and_archived_at"
    t.index ["user_id", "name"], name: "index_medications_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_medications_on_user_id"
  end

  create_table "period_days", force: :cascade do |t|
    t.integer "user_id", null: false
    t.date "date", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "lower(hex(randomblob(16)))" }, null: false
    t.index ["user_id", "date"], name: "index_period_days_on_user_id_and_date", unique: true
    t.index ["user_id"], name: "index_period_days_on_user_id"
    t.index ["uuid"], name: "index_period_days_on_uuid", unique: true
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "endpoint", null: false
    t.string "p256dh", null: false
    t.string "auth", null: false
    t.string "locale", default: "fr", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "treatment_periods", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "medication_id", null: false
    t.date "started_on", null: false
    t.date "ended_on"
    t.string "dose"
    t.string "stop_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["medication_id"], name: "index_treatment_periods_on_medication_id"
    t.index ["user_id"], name: "index_treatment_periods_on_user_id"
    t.check_constraint "ended_on IS NULL OR ended_on >= started_on", name: "treatment_periods_dates_in_order"
  end

  create_table "triggers", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "key"
    t.index "user_id, lower(name)", name: "index_triggers_on_user_id_and_lower_name", unique: true
    t.index ["user_id", "key"], name: "index_triggers_on_user_id_and_key", unique: true, where: "key IS NOT NULL"
    t.index ["user_id"], name: "index_triggers_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.datetime "health_data_consent_given_at"
    t.text "health_data_consent_text"
    t.string "health_data_consent_version"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.datetime "updated_at", null: false
    t.boolean "track_cycle", default: false, null: false
    t.string "daily_reminder_at"
    t.string "time_zone", default: "Europe/Brussels", null: false
    t.date "daily_reminder_sent_on"
    t.boolean "ongoing_check", default: false, null: false
    t.datetime "onboarding_dismissed_at"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["health_data_consent_version"], name: "index_users_on_health_data_consent_version"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  add_foreign_key "api_tokens", "users"
  add_foreign_key "daily_checks", "users"
  add_foreign_key "deletions", "users"
  add_foreign_key "episode_triggers", "episodes"
  add_foreign_key "episode_triggers", "triggers"
  add_foreign_key "episodes", "users"
  add_foreign_key "medication_intakes", "episodes"
  add_foreign_key "medication_intakes", "medications"
  add_foreign_key "medications", "users"
  add_foreign_key "period_days", "users"
  add_foreign_key "push_subscriptions", "users"
  add_foreign_key "treatment_periods", "medications"
  add_foreign_key "treatment_periods", "users"
  add_foreign_key "triggers", "users"
end
