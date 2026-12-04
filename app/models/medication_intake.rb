# One dose of a medication taken for an episode.
class MedicationIntake < ApplicationRecord
  EFFECTS = %w[none partial good].freeze

  belongs_to :episode, inverse_of: :medication_intakes
  belongs_to :medication

  before_validation { self.dose = dose.to_s.strip.presence; self.effect = effect.presence }
  before_validation :apply_taken_moment

  validates :dose, length: { maximum: 50 }
  validates :effect, inclusion: { in: EFFECTS }, allow_nil: true
  # The day it was taken, counted from the day the attack began: 0 that day, 1 the next... -1 the evening before.
  validates :taken_day_offset, numericality: { only_integer: true, in: -1..Episode::MAX_SPAN_DAYS }, allow_nil: true
  validate :medication_belongs_to_episode_user

  # The intakes of `user` taken on a day of `range` (an attack lasts a week at most), with their episode and medication.
  def self.taken_during(user, range)
    joins(:episode).includes(:episode, :medication)
                   .where(episodes: { user_id: user.id, occurred_on: (range.first - Episode::MAX_SPAN_DAYS)..(range.last + 1) })
                   .select { |intake| range.cover?(intake.taken_on) }
  end

  # taken_time is a time of day, on the day given by taken_day_offset. Without that day (doses noted before it existed)
  # the moment is the one nearest to the start of the attack (within 12 hours either way): after midnight in an attack
  # that began in the evening it is the next day; shortly before an attack that began just after midnight it is the
  # evening before.
  def taken_at
    return unless taken_time && episode

    day = episode.occurred_on + taken_day_offset.to_i
    at = Time.zone.local(day.year, day.month, day.day, taken_time.hour, taken_time.min)
    started = episode.started_at
    if started && taken_day_offset.nil?
      at += 1.day if started - at > 12.hours
      at -= 1.day if at - started > 12.hours
    end
    at
  end

  # The day the dose was taken, the one its treatment mark and its count go to: the day noted, else the day its time
  # points to, else the day the attack began.
  def taken_on
    return unless episode
    return episode.occurred_on + taken_day_offset if taken_day_offset

    taken_at&.to_date || episode.occurred_on
  end

  # A dose taken at `moment` (a time): its time of day and the day it fell on, set once the episode is known.
  attr_writer :taken_moment

  private

  def apply_taken_moment
    return unless @taken_moment && episode

    self.taken_time = @taken_moment.strftime("%H:%M")
    self.taken_day_offset = (@taken_moment.to_date - episode.occurred_on).to_i
    @taken_moment = nil
  end

  def medication_belongs_to_episode_user
    return if medication.nil? || episode.nil? || medication.user_id == episode.user_id

    errors.add(:medication, :invalid)
  end
end
