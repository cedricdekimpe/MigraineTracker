# frozen_string_literal: true

# Builds the JSON backup of a user's data (format version 6: a dose has the day it was taken, taken_on, when it is
# known). DataImporter reads the same shape back.
class DataExporter
  FORMAT_VERSION = 6

  def initialize(user)
    @user = user
  end

  def as_hash
    {
      format_version: FORMAT_VERSION,
      exported_at: Time.current.iso8601,
      user_email: @user.email,
      medications: medications.map { |medication| medication_hash(medication) },
      triggers: triggers.map { |trigger| { name: trigger.name } },
      period_days: @user.period_days.order(:date).pluck(:date).map(&:iso8601),
      daily_checks: @user.daily_checks.order(:date).map { |check| daily_check_hash(check) },
      episodes: episodes.map { |episode| episode_hash(episode) }
    }
  end

  private

  def medications
    @medications ||= @user.medications.includes(:treatment_periods).order(:name)
  end

  def triggers
    @triggers ||= @user.triggers.alphabetical
  end

  def episodes
    @episodes ||= @user.episodes.includes(medication_intakes: :medication).includes(:triggers).order(:occurred_on, :started_time, :id)
  end

  def medication_hash(medication)
    {
      name: medication.name,
      kind: medication.kind,
      default_dose: medication.default_dose,
      archived: medication.archived?,
      periods: medication.treatment_periods.chronological.map { |period| period_hash(period) },
      created_at: medication.created_at.iso8601
    }
  end

  def daily_check_hash(check)
    { date: check.date.iso8601, sleep: check.sleep, stress: check.stress, skipped_meal: check.skipped_meal, caffeine: check.caffeine }
  end

  def period_hash(period)
    { started_on: period.started_on.iso8601, ended_on: period.ended_on&.iso8601, dose: period.dose, stop_reason: period.stop_reason }
  end

  def episode_hash(episode)
    {
      occurred_on: episode.occurred_on.iso8601,
      started_time: episode.started_time&.strftime("%H:%M"),
      duration_minutes: episode.duration_minutes,
      aura: episode.aura,
      pain_kind: episode.pain_kind,
      intensity: episode.intensity,
      nausea: episode.nausea,
      notes: episode.notes,
      triggers: episode.triggers.map(&:name).sort,
      medications: episode.medication_intakes.map do |intake|
        { name: intake.medication.name, dose: intake.dose, taken_time: intake.taken_time&.strftime("%H:%M"),
          taken_on: (intake.taken_on.iso8601 if intake.taken_day_offset), effect: intake.effect }
      end,
      created_at: episode.created_at.iso8601
    }
  end
end
