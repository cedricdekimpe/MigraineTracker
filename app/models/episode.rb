# One headache-type event: pain (migraine or plain headache), an aura, or both.
# An aura can precede a migraine or occur alone, so the two are independent fields.
class Episode < ApplicationRecord
  PAIN_KINDS = %w[migraine headache].freeze
  NAUSEAS = %w[none nausea vomiting].freeze
  # An attack longer than 72 h is, by definition, a status migrainosus (ICHD-3 1.4.1): worth telling a
  # doctor. It is recorded as it is, up to a week, instead of being cut.
  LONG_ATTACK_MINUTES = 72 * 60
  MAX_DURATION_MINUTES = 7 * 24 * 60
  # So an attack that touches a day began at most this many days before it.
  MAX_SPAN_DAYS = MAX_DURATION_MINUTES / (24 * 60)
  # A migraine day is a calendar day with headache lasting at least 30 minutes (IHS guidelines for trials in episodic
  # migraine, 2020, 1.3.1.1). An attack that goes on past midnight counts for the next day from that much pain on it.
  MIN_MINUTES_ON_A_DAY = 30

  belongs_to :user
  has_many :medication_intakes, -> { order(:id) }, dependent: :destroy, inverse_of: :episode
  has_many :medications, through: :medication_intakes
  has_many :episode_triggers, dependent: :destroy
  has_many :triggers, through: :episode_triggers

  accepts_nested_attributes_for :medication_intakes, allow_destroy: true,
    reject_if: ->(attributes) { attributes["id"].blank? && attributes["medication_id"].blank? }

  before_validation :normalize_pain
  before_validation { self.nausea = nausea.presence }

  validates :occurred_on, presence: true, journal_date: true
  validates :pain_kind, inclusion: { in: PAIN_KINDS }, allow_nil: true
  validates :nausea, inclusion: { in: NAUSEAS }, allow_nil: true
  validates :intensity, presence: true, if: :pain?
  validates :intensity, numericality: { only_integer: true, in: 1..10 }, allow_nil: true
  validates :duration_minutes, numericality: { only_integer: true, in: 1..MAX_DURATION_MINUTES }, allow_nil: true
  validate :aura_or_pain
  validate :triggers_belong_to_user

  scope :for_month, ->(date) { where(occurred_on: date.beginning_of_month..date.end_of_month) }
  # Started with "I have a headache now" and not closed yet (older than a week = forgotten, ignored).
  scope :ongoing, -> { where(ongoing: true, occurred_on: 7.days.ago.to_date..) }
  scope :chronological, -> { order(:occurred_on, :started_time, :id) }

  # Start instant, when a start time is known.
  def started_at
    return unless started_time

    Time.zone.local(occurred_on.year, occurred_on.month, occurred_on.day, started_time.hour, started_time.min)
  end

  # When the attack ended, or now while it is under way (a week after it began at most). Without a start time it is
  # counted from midnight; nil when neither a duration nor "in progress" says how long it lasted.
  def ends_at(now: Time.current)
    start = started_at || occurred_on.in_time_zone
    if ongoing?
      now.clamp(start, start + MAX_DURATION_MINUTES.minutes)
    elsif duration_minutes
      start + duration_minutes.clamp(0, MAX_DURATION_MINUTES).minutes
    end
  end

  # The calendar days the attack counts for: the day it began, then each following day with at least 30 minutes of it.
  # A three-day attack is three days on the sheet and in every count, as on the paper calendar.
  def dates(now: Time.current)
    finish = ends_at(now: now)
    return [ occurred_on ] unless finish

    last = finish.to_date
    last -= 1 if finish - finish.beginning_of_day < MIN_MINUTES_ON_A_DAY.minutes
    (occurred_on..[ last, occurred_on ].max).to_a
  end

  # The episodes of the current scope (in its order) for each day of `range` they count for: date => episodes.
  def self.by_date(range, now: Time.current)
    where(occurred_on: (range.first - MAX_SPAN_DAYS)..range.last).each_with_object({}) do |episode, index|
      episode.dates(now: now).each { |date| (index[date] ||= []) << episode if range.cover?(date) }
    end
  end

  def pain?
    pain_kind.present?
  end

  # Longer than 72 h, whether the duration was entered or is still running.
  def long_attack?(now: Time.current)
    minutes = duration_minutes || (ongoing? && started_at ? (now - started_at) / 60 : nil)
    minutes.present? && minutes > LONG_ATTACK_MINUTES
  end

  # Compact label for calendars: M (migraine), H (headache), A (aura alone), MA / HA (pain preceded by aura).
  def code
    "#{pain_kind&.first&.upcase}#{'A' if aura?}"
  end

  private

  def normalize_pain
    self.pain_kind = pain_kind.presence
    self.intensity = nil unless pain?
  end

  def aura_or_pain
    errors.add(:base, :aura_or_pain) unless aura? || pain?
  end

  def triggers_belong_to_user
    return if triggers.all? { |trigger| trigger.user_id == user_id }

    errors.add(:triggers, :invalid)
  end
end
