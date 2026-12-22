# The issue of 17 December was made by mistake when the weekday was changed (see
# AutoUpdate.period); it overlaps the one of 21 December.
class RemoveExtraWeeklyIssue < ActiveRecord::Migration[8.1]
  def up = execute("DELETE FROM weekly_reports WHERE week = '2026-12-17'")
  def down = nil
end
