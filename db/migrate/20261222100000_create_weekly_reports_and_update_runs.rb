class CreateWeeklyReportsAndUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :weekly_reports do |t|
      t.date :week, null: false, index: { unique: true } # the day of the newer list
      t.date :prev_week, null: false
      t.jsonb :data, null: false, default: {}
      t.timestamps
    end

    create_table :update_runs do |t|
      t.string :kind, null: false
      t.date :period, null: false
      t.string :status, null: false
      t.boolean :manual, null: false, default: false
      t.string :message
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
      t.index %i[kind period]
    end
  end
end
