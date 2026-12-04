require "test_helper"

class MedicationIntakeTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
    @attack = @user.episodes.create!(occurred_on: Date.new(2026, 12, 2), started_time: "20:00", duration_minutes: 2 * 24 * 60,
                                      pain_kind: "migraine", intensity: 6)
  end

  def intake(**attributes)
    @attack.medication_intakes.create!({ medication: medications(:ibuprofen) }.merge(attributes))
  end

  test "a dose with its day is taken that day, at its time" do
    dose = intake(taken_time: "09:00", taken_day_offset: 2)

    assert_equal Date.new(2026, 12, 4), dose.taken_on
    assert_equal Time.zone.local(2026, 12, 4, 9), dose.taken_at
  end

  test "a dose without its day is placed nearest to the start of the attack, as before" do
    assert_equal Time.zone.local(2026, 12, 3, 1), intake(taken_time: "01:00").taken_at
    assert_equal Date.new(2026, 12, 3), intake(taken_time: "01:00").taken_on
    assert_equal Date.new(2026, 12, 2), intake(taken_time: "21:00").taken_on
    assert_equal Date.new(2026, 12, 2), intake.taken_on, "no time: the day the attack began"
  end

  test "a moment sets both the time and the day" do
    dose = intake(taken_moment: Time.zone.local(2026, 12, 3, 14, 5))

    assert_equal [ "14:05", 1 ], [ dose.taken_time.strftime("%H:%M"), dose.taken_day_offset ]
  end

  test "the day stays within a week of the attack" do
    assert intake(taken_day_offset: -1).valid?
    assert_raises(ActiveRecord::RecordInvalid) { intake(taken_day_offset: 8) }
    assert_raises(ActiveRecord::RecordInvalid) { intake(taken_day_offset: -2) }
  end

  test "taken_during finds the doses taken in a range, from attacks begun before it too" do
    first = intake(taken_time: "21:00", taken_day_offset: 0)
    second = intake(taken_time: "09:00", taken_day_offset: 1)

    assert_equal [ second ], MedicationIntake.taken_during(@user, Date.new(2026, 12, 3)..Date.new(2026, 12, 31))
    assert_equal [ first ], MedicationIntake.taken_during(@user, Date.new(2026, 12, 2)..Date.new(2026, 12, 2))
    assert_empty MedicationIntake.taken_during(users(:two), Date.new(2026, 12, 1)..Date.new(2026, 12, 31))
  end
end
