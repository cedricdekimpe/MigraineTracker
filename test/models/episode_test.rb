require "test_helper"

class EpisodeTest < ActiveSupport::TestCase
  def build(attributes = {})
    users(:one).episodes.new({ occurred_on: Date.current, pain_kind: "migraine", intensity: 5 }.merge(attributes))
  end

  test "a migraine with an intensity is valid" do
    assert build.valid?
  end

  test "nausea is optional and limited to none, nausea or vomiting" do
    assert build.valid?
    Episode::NAUSEAS.each { |value| assert build(nausea: value).valid?, value }
    assert_nil build(nausea: "").tap(&:valid?).nausea
    assert_not build(nausea: "dizzy").valid?
  end

  test "the date is neither in the future nor before 1900" do
    assert build(occurred_on: Date.new(1900, 1, 1)).valid?

    future = build(occurred_on: Date.current + 1)
    assert_not future.valid?
    assert future.errors.of_kind?(:occurred_on, :future)

    too_old = build(occurred_on: Date.new(1899, 12, 31))
    assert_not too_old.valid?
    assert too_old.errors.of_kind?(:occurred_on, :too_early)
  end

  test "aura alone is valid and needs no intensity" do
    episode = build(pain_kind: nil, intensity: nil, aura: true)
    assert episode.valid?, episode.errors.full_messages.to_sentence
  end

  test "an aura can precede a migraine or a headache" do
    assert build(aura: true).valid?
    assert build(aura: true, pain_kind: "headache").valid?
  end

  test "needs an aura or a pain" do
    episode = build(pain_kind: nil, intensity: nil, aura: false)
    assert_not episode.valid?
    assert_includes episode.errors.full_messages.to_sentence, "aura"
  end

  test "pain requires an intensity between 1 and 10" do
    assert_not build(intensity: nil).valid?
    assert_not build(intensity: 0).valid?
    assert_not build(intensity: 11).valid?
    assert build(intensity: 1).valid?
    assert build(intensity: 10).valid?
  end

  test "intensity is dropped when there is no pain" do
    episode = build(pain_kind: "", intensity: 8, aura: true)
    episode.valid?
    assert_nil episode.intensity
    assert_nil episode.pain_kind
  end

  test "unknown pain kinds are rejected" do
    assert_not build(pain_kind: "strong").valid?
  end

  test "an attack can last up to a week and is flagged beyond 72 hours" do
    assert build(duration_minutes: 7 * 24 * 60).valid?
    assert_not build(duration_minutes: 7 * 24 * 60 + 1).valid?
    assert_not build(duration_minutes: 72 * 60).long_attack?
    assert build(duration_minutes: 72 * 60 + 1).long_attack?
  end

  test "a running attack is long once it passes 72 hours" do
    now = Time.zone.local(2026, 10, 22, 12, 0)
    running = Episode.new(occurred_on: Date.new(2026, 10, 20), started_time: "08:00", ongoing: true)
    assert_not running.long_attack?(now: now)
    assert running.long_attack?(now: now + 1.day)
  end

  test "duration is optional but bounded" do
    assert build(duration_minutes: nil).valid?
    assert build(duration_minutes: 90).valid?
    assert_not build(duration_minutes: 0).valid?
    assert_not build(duration_minutes: Episode::MAX_DURATION_MINUTES + 1).valid?
  end

  test "several episodes can happen on the same day" do
    day = episodes(:migraine_with_aura).occurred_on
    assert_equal 2, users(:one).episodes.where(occurred_on: day).count
    assert build(occurred_on: day).save
  end

  test "code summarises pain and aura" do
    assert_equal "MA", episodes(:migraine_with_aura).code
    assert_equal "H", episodes(:headache).code
    assert_equal "A", episodes(:aura_only).code
    assert_equal "M", episodes(:second_same_day).code
  end

  test "cannot use another user's trigger" do
    episode = build
    episode.triggers << triggers(:other_users_trigger)
    assert_not episode.valid?
  end

  test "intakes are created through nested attributes and blank ones ignored" do
    episode = build(medication_intakes_attributes: [
      { medication_id: medications(:ibuprofen).id, dose: " 200 mg ", effect: "good" },
      { medication_id: "", dose: "ignored" }
    ])
    assert episode.save
    assert_equal 1, episode.medication_intakes.count
    assert_equal "200 mg", episode.medication_intakes.first.dose
  end

  test "cannot take another user's medication" do
    episode = build(medication_intakes_attributes: [ { medication_id: medications(:aspirin).id } ])
    assert_not episode.save
  end

  test "destroying an episode removes its intakes and trigger links" do
    episode = episodes(:migraine_with_aura)
    assert_difference [ "MedicationIntake.count", "EpisodeTrigger.count" ], -2 do
      episode.destroy
    end
  end

  test "for_month selects the month" do
    month = episodes(:migraine_with_aura).occurred_on
    assert_includes users(:one).episodes.for_month(month), episodes(:migraine_with_aura)
    assert_not_includes users(:one).episodes.for_month(month - 3.months), episodes(:migraine_with_aura)
  end

  test "start time is a wall-clock value, unaffected by the time zone" do
    episode = users(:one).episodes.create!(occurred_on: "2026-07-01", pain_kind: "migraine", intensity: 4, started_time: "08:30")

    assert_equal "08:30", episode.reload.started_time.strftime("%H:%M")
    assert_equal Time.zone.local(2026, 7, 1, 8, 30), episode.started_at
    assert_equal "Brussels", Time.zone.name
  end

  test "ongoing scope ignores closed and forgotten episodes" do
    user = users(:one)
    open_one = user.episodes.create!(occurred_on: Date.current, pain_kind: "migraine", intensity: 4, ongoing: true)
    user.episodes.create!(occurred_on: Date.current, pain_kind: "migraine", intensity: 4)
    user.episodes.create!(occurred_on: Date.current - 8, pain_kind: "migraine", intensity: 4, ongoing: true)

    assert_equal [ open_one ], user.episodes.ongoing.to_a
  end

  # --- the days an attack counts for -----------------------------------------

  def attack(**attributes)
    build({ occurred_on: Date.new(2026, 12, 2), started_time: "20:00" }.merge(attributes))
  end

  test "an attack counts for the day it began and each later day with 30 minutes of it" do
    day = Date.new(2026, 12, 2)

    assert_equal [ day ], attack(duration_minutes: 60).dates
    assert_equal [ day ], attack(duration_minutes: 4 * 60).dates, "ends at midnight sharp"
    assert_equal [ day ], attack(duration_minutes: 4 * 60 + 29).dates, "29 minutes after midnight"
    assert_equal [ day, day + 1 ], attack(duration_minutes: 4 * 60 + 30).dates
    assert_equal (day..day + 2).to_a, attack(duration_minutes: 2 * 24 * 60).dates
  end

  test "without a duration an attack counts for its day, without a start time from midnight" do
    day = Date.new(2026, 12, 2)

    assert_equal [ day ], attack.dates
    assert_equal [ day ], attack(started_time: nil, duration_minutes: 24 * 60).dates
    assert_equal [ day, day + 1 ], attack(started_time: nil, duration_minutes: 25 * 60).dates
  end

  test "an attack in progress counts up to today, a week at most" do
    day = Date.new(2026, 12, 2)

    travel_to Time.zone.local(2026, 12, 4, 10) do
      assert_equal (day..day + 2).to_a, attack(ongoing: true).dates
    end
    travel_to Time.zone.local(2026, 12, 20, 10) do
      assert_equal (day..day + 7).to_a, attack(ongoing: true).dates
    end
  end

  test "a duration out of range still gives a week at most" do
    assert_equal 8, attack(duration_minutes: 10**9).dates.size
  end

  test "by_date lists the attacks under every day they count for, those begun before the range included" do
    user = users(:one)
    user.episodes.destroy_all
    long = user.episodes.create!(occurred_on: Date.new(2026, 11, 29), started_time: "10:00", duration_minutes: 3 * 24 * 60, pain_kind: "migraine", intensity: 5)
    short = user.episodes.create!(occurred_on: Date.new(2026, 12, 2), pain_kind: "headache", intensity: 3)

    index = user.episodes.chronological.by_date(Date.new(2026, 12, 1)..Date.new(2026, 12, 31))

    assert_equal [ Date.new(2026, 12, 1), Date.new(2026, 12, 2) ], index.keys.sort
    assert_equal [ long ], index[Date.new(2026, 12, 1)]
    assert_equal [ long, short ], index[Date.new(2026, 12, 2)]
  end
end
