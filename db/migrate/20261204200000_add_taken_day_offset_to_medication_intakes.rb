# A dose knew only its time of day, so in an attack over several days a dose taken on the second day counted for the
# first. It now has its day, counted from the day the attack began (0 that day, 1 the next, -1 the evening before).
#
# Doses noted with "J'ai mal" while an attack over several days was under way get their day back from the moment of
# the tap (when they were created). Every other dose keeps no day and is placed as before, nearest to the attack's start.
class AddTakenDayOffsetToMedicationIntakes < ActiveRecord::Migration[8.1]
  class Intake < ActiveRecord::Base
    self.table_name = "medication_intakes"
  end

  class Attack < ActiveRecord::Base
    self.table_name = "episodes"
  end

  def up
    add_column :medication_intakes, :taken_day_offset, :integer

    Intake.reset_column_information
    Intake.where.not(taken_time: nil).find_each do |intake|
      attack = Attack.find_by(id: intake.episode_id)
      offset = attack && offset_from_tap(intake, attack)
      intake.update_columns(taken_day_offset: offset) if offset
    end
  end

  def down
    remove_column :medication_intakes, :taken_day_offset
  end

  private

  def offset_from_tap(intake, attack)
    return unless attack.started_time && (attack.duration_minutes || attack.ongoing)

    day = attack.occurred_on
    start = Time.zone.local(day.year, day.month, day.day, attack.started_time.hour, attack.started_time.min)
    finish = attack.ongoing ? Time.current : start + attack.duration_minutes.minutes
    return if finish.to_date == day # one day: nothing to correct

    tapped = intake.created_at.in_time_zone
    return unless tapped.between?(start - 12.hours, finish + 1.hour) # added later, from the form: no clue

    at = Time.zone.local(tapped.year, tapped.month, tapped.day, intake.taken_time.hour, intake.taken_time.min)
    at -= 1.day if at > tapped + 5.minutes # a time corrected to before midnight
    offset = (at.to_date - day).to_i
    offset if offset.between?(-1, 7)
  end
end
