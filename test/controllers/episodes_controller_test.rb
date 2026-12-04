require "test_helper"

class EpisodesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @user = users(:one)
    sign_in @user
  end

  test "requires authentication" do
    sign_out @user
    get episodes_path
    assert_redirected_to new_user_session_path
  end

  # --- the sheet (calendar) --------------------------------------------------

  test "the journal shows the paper sheet: a quarter of three months with the four rows" do
    day = episodes(:migraine_with_aura).occurred_on
    get episodes_path(month: day.strftime("%Y-%m"))

    assert_response :success
    quarter = Sheet.quarter_of(day.beginning_of_month)
    quarter.each { |month| assert_select "section[data-month='#{month.strftime('%Y-%m')}']", minimum: 1 }
    assert_select "table[class*=border-collapse]", count: 3
    %w[type intensity treatment].each { |row| assert_select "td[data-attribute=#{row}]", minimum: 1 }
  end

  test "a day cell carries the letter, the strongest intensity and the treatment, and opens the day" do
    day = episodes(:migraine_with_aura).occurred_on # a migraine with aura and a second migraine, Ibuprofen + Paracetamol
    get episodes_path(month: day.strftime("%Y-%m"))

    assert_select "table td[data-day='#{day.day}'][data-attribute=type] a[href*='date=#{day.iso8601}']", text: /M/
    assert_select "table td[data-day='#{day.day}'][data-attribute=type] sup", text: "a" # aura with pain
    assert_select "table td[data-day='#{day.day}'][data-attribute=intensity]", text: /7/
    assert_select "table td[data-day='#{day.day}'][data-attribute=treatment]", text: /X/
  end

  test "a headache is a T and an isolated aura an A" do
    get episodes_path(month: episodes(:headache).occurred_on.strftime("%Y-%m"))
    assert_select "table td[data-day='#{episodes(:headache).occurred_on.day}'][data-attribute=type]", text: /T/

    get episodes_path(month: episodes(:aura_only).occurred_on.strftime("%Y-%m"))
    assert_select "table td[data-day='#{episodes(:aura_only).occurred_on.day}'][data-attribute=type]", text: /A/
  end

  test "triptans are written t" do
    triptan = @user.medications.create!(name: "Sumatriptan", kind: "triptan")
    episodes(:headache).medication_intakes.create!(medication: triptan)
    day = episodes(:headache).occurred_on
    get episodes_path(month: day.strftime("%Y-%m"))

    assert_select "table td[data-day='#{day.day}'][data-attribute=treatment]", text: /X.*t/m
  end

  test "the cycle row only exists with cycle tracking, and marks period days with 0" do
    get episodes_path
    assert_select "td[data-attribute=cycle]", count: 0
    assert_select "dt", text: "0", count: 0 # no cycle line in the legend

    @user.reload.update!(track_cycle: true)
    day = period_days(:day_of_headache).date
    get episodes_path(month: day.strftime("%Y-%m"))
    assert_select "table td[data-day='#{day.day}'][data-attribute=cycle]", text: /0/
    assert_select "dt", text: "0"
  end

  test "day numbers link to a new episode that day, but not in the future" do
    get episodes_path
    assert_select "th a[href*='/episodes/new?date=#{Date.current.iso8601}']"
    future = Date.current + 3
    assert_select "th a[href*='date=#{future.iso8601}']", count: 0 if future.month == Date.current.month
  end

  test "months are tinted with the paper's yellow, pink and blue" do
    get episodes_path(month: "2026-01")
    assert_select "section[data-month='2026-01'].border-amber-400"
    assert_select "section[data-month='2026-02'].border-rose-400"
    assert_select "section[data-month='2026-03'].border-sky-400"
  end

  test "navigation moves a quarter at a time on large screens and a month on phones" do
    get episodes_path(month: "2026-05")

    assert_select "nav[aria-label=Quarters] a[href*='month=2026-01']" # previous quarter
    assert_select "nav[aria-label=Quarters] a[href*='month=2026-07']" # next quarter
    assert_select "nav[aria-label=Months] a[href*='month=2026-04']"
    assert_select "nav[aria-label=Months] a[href*='month=2026-06']"
  end

  test "phones get one row per day, the empty ones inviting to add an episode" do
    day = episodes(:migraine_with_aura).occurred_on
    get episodes_path(month: day.strftime("%Y-%m"))

    assert_select "li[data-date='#{day.iso8601}'] a[href*='history'][href*='date=#{day.iso8601}']"
    assert_select "li[data-date='#{day.iso8601}'] [data-attribute=type]", text: /M/
    assert_select "li[data-date='#{day.iso8601}'] [data-attribute=intensity]", text: /7/
    assert_select "ol > li", count: day.end_of_month.day

    empty = (day.beginning_of_month..day.end_of_month).find { |d| d <= Date.current && @user.episodes.where(occurred_on: d).none? }
    assert_select "li[data-date='#{empty.iso8601}'] a[href*='/episodes/new'][href*='date=#{empty.iso8601}']"
  end

  test "future days are not links" do
    future = Date.current + 1
    get episodes_path(month: future.strftime("%Y-%m"))

    assert_select "li[data-date='#{future.iso8601}'] a", count: 0
  end

  test "today is marked" do
    get episodes_path
    assert_select "li[data-date='#{Date.current.iso8601}'] a.ring-primary"
  end

  test "the monthly summary and the legend are there" do
    get episodes_path(month: episodes(:migraine_with_aura).occurred_on.strftime("%Y-%m"))

    assert_select "[data-month-summary]", text: /days with pain/
    assert_select "details[data-legend] dt", text: "X"
    assert_select "details[data-legend] dt", text: "t"
  end

  test "the journal is in French under /fr and uses the paper's wording" do
    get episodes_path(locale: "fr")

    assert_match(/Migraine \(M\) \/ Maux de tête \(T\)/, response.body)
    assert_match(/Intensité de la douleur/, response.body)
    assert_match(/Traitement aigu/, response.body)
    assert_match(/Légende/, response.body)
  end

  test "the journal links to the PDF report for the displayed year" do
    get episodes_path(month: "2025-06")
    assert_select "a[href$='/episodes/yearly.pdf?year=2025']", text: /Doctor report/
  end

  test "with several years in the journal, the report asks which year, the displayed one first" do
    @user.episodes.create!(occurred_on: Date.new(2023, 3, 2), pain_kind: "migraine", intensity: 5)
    get episodes_path(month: "2025-06")

    assert_select "form[data-report-form][action$='/episodes/yearly.pdf'][method=get]" do
      assert_select "select[name=year] option", Date.current.year - 2023 + 1
      assert_select "select[name=year] option[selected]", text: "2025"
      assert_select "button", text: /Doctor report/
    end

    get yearly_episodes_path(year: "2023", format: :pdf)
    assert_response :success
    assert_includes response.headers["Content-Disposition"], "migraine-calendar-2023.pdf"
  end

  test "an unreadable month falls back to the current one" do
    get episodes_path(month: "nonsense")
    assert_response :success
    assert_select "section[data-month='#{Date.current.strftime('%Y-%m')}']", minimum: 1
  end

  # --- new / create ---------------------------------------------------------

  test "new form defaults to today and offers chips" do
    get new_episode_path

    assert_response :success
    assert_select "input[type=date][value='#{Date.current.iso8601}']"
    assert_select "input[name='episode[pain_kind]']", count: 3
    assert_select "input[name='episode[intensity]']", count: 10
    assert_select "input[name='episode[medication_ids][]']", count: @user.medications.active.where.not(kind: "preventive").count
    assert_select "input[name='episode[medication_ids][]'][value='#{medications(:propranolol).id}']", count: 0 # preventives are periods, not doses
    assert_select "input[name='episode[trigger_ids][]']", count: @user.triggers.count
  end

  test "an old episode that has a preventive intake keeps it on edit" do
    episode = episodes(:migraine_with_aura)
    episode.medication_intakes.create!(medication: medications(:propranolol))
    get edit_episode_path(id: episode.id)
    assert_select "input[name='episode[medication_ids][]'][value='#{medications(:propranolol).id}'][checked]"
  end

  test "new form can be prefilled with a date" do
    get new_episode_path(date: "2025-03-02")
    assert_select "input[type=date][value='2025-03-02']"
  end

  test "new form hides archived medications and suggests the ones you don't have" do
    get new_episode_path

    assert_select "input[name='episode[medication_ids][]'][value='#{medications(:old_med).id}']", count: 0
    assert_select "input[name='episode[suggested_medications][]'][value='Ibuprofen']", count: 0
    assert_select "input[name='episode[suggested_medications][]'][value='Sumatriptan']"
  end

  test "cycle checkbox only appears with cycle tracking" do
    get new_episode_path
    assert_select "input[name='episode[period_day]']", count: 0

    @user.reload.update!(track_cycle: true)
    get new_episode_path
    assert_select "input[name='episode[period_day]'][type=checkbox]"
  end

  test "the period box edits the bleeding day of the episode's date" do
    @user.update!(track_cycle: true)
    date = Date.current - 3.days

    assert_difference -> { @user.period_days.count }, 1 do
      post episodes_path, params: { episode: { occurred_on: date, pain_kind: "migraine", intensity: 5, period_day: "1" } }
    end
    assert @user.period_days.exists?(date: date)

    episode = @user.episodes.find_by!(occurred_on: date)
    get edit_episode_path(id: episode.id)
    assert_select "input[name='episode[period_day]'][type=checkbox][checked]"

    patch episode_path(id: episode.id), params: { episode: { period_day: "0" } }
    assert_not @user.period_days.exists?(date: date)
  end

  test "an episode saved without the period box leaves the bleeding days alone" do
    @user.update!(track_cycle: true)
    date = period_days(:day_of_headache).date
    post episodes_path, params: { episode: { occurred_on: date, pain_kind: "headache", intensity: 3 } }
    assert @user.period_days.exists?(date: date)
  end

  test "creates a minimal episode" do
    assert_difference "@user.episodes.count", 1 do
      post episodes_path, params: { episode: { occurred_on: "2025-02-03", pain_kind: "migraine", intensity: "6" } }
    end

    assert_redirected_to episodes_path(month: "2025-02")
    episode = @user.episodes.find_by!(occurred_on: "2025-02-03")
    assert_equal "migraine", episode.pain_kind
    assert_equal 6, episode.intensity
    assert_not episode.aura?
  end

  test "creates an aura without pain" do
    post episodes_path, params: { episode: { occurred_on: "2025-02-04", pain_kind: "", intensity: "9", aura: "1" } }

    episode = @user.episodes.find_by!(occurred_on: "2025-02-04")
    assert episode.aura?
    assert_nil episode.pain_kind
    assert_nil episode.intensity
  end

  test "rejects an episode with neither aura nor pain" do
    assert_no_difference "Episode.count" do
      post episodes_path, params: { episode: { occurred_on: "2025-02-05", pain_kind: "", aura: "0" } }
    end
    assert_response :unprocessable_entity
  end

  test "ticked medications become intakes with the default dose" do
    ibuprofen = medications(:ibuprofen)

    post episodes_path, params: { episode: { occurred_on: "2025-02-06", pain_kind: "headache", intensity: "3", medication_ids: [ ibuprofen.id, medications(:paracetamol).id ] } }

    episode = @user.episodes.find_by!(occurred_on: "2025-02-06")
    assert_equal 2, episode.medication_intakes.count
    assert_equal "400 mg", episode.medication_intakes.find_by!(medication: ibuprofen).dose
  end

  test "new medications can be typed or picked from suggestions without leaving the form" do
    assert_difference "@user.medications.count", 2 do
      post episodes_path, params: { episode: {
        occurred_on: "2025-02-07", pain_kind: "migraine", intensity: "8",
        new_medication_names: "Sumatriptan 50, ibuprofen",
        suggested_medications: [ "Rizatriptan" ]
      } }
    end

    episode = @user.episodes.find_by!(occurred_on: "2025-02-07")
    assert_equal [ "Ibuprofen", "Rizatriptan", "Sumatriptan 50" ], episode.medications.map(&:name).sort
  end

  test "typing the name of an archived medication brings it back" do
    post episodes_path, params: { episode: { occurred_on: "2025-02-08", pain_kind: "migraine", intensity: "4", new_medication_names: "old med" } }

    assert_not medications(:old_med).reload.archived?
    assert_includes @user.episodes.find_by!(occurred_on: "2025-02-08").medications, medications(:old_med)
  end

  test "another user's medication id is ignored" do
    post episodes_path, params: { episode: { occurred_on: "2025-02-09", pain_kind: "migraine", intensity: "4", medication_ids: [ medications(:aspirin).id ] } }

    assert_empty @user.episodes.find_by!(occurred_on: "2025-02-09").medications
  end

  test "ticked and typed triggers are attached" do
    assert_difference "@user.triggers.count", 1 do
      post episodes_path, params: { episode: {
        occurred_on: "2025-02-10", pain_kind: "migraine", intensity: "5",
        trigger_ids: [ triggers(:stress).id ], new_trigger_names: "Chocolate, stress"
      } }
    end

    names = @user.episodes.find_by!(occurred_on: "2025-02-10").triggers.map(&:name).sort
    assert_equal [ "Chocolate", "Stress" ], names
  end

  test "another user's trigger id is ignored" do
    post episodes_path, params: { episode: { occurred_on: "2025-02-11", pain_kind: "migraine", intensity: "5", trigger_ids: [ triggers(:other_users_trigger).id ] } }

    assert_empty @user.episodes.find_by!(occurred_on: "2025-02-11").triggers
  end

  test "a failed save creates no medication or trigger" do
    assert_no_difference [ "Medication.count", "Trigger.count", "Episode.count" ] do
      post episodes_path, params: { episode: { occurred_on: "2025-02-12", pain_kind: "", new_medication_names: "Brand New", new_trigger_names: "Brand New" } }
    end
    assert_response :unprocessable_entity
  end

  # --- edit / update --------------------------------------------------------

  test "edit shows existing choices and intake details" do
    episode = episodes(:migraine_with_aura)
    get edit_episode_path(id: episode)

    assert_response :success
    assert_select "input[name='episode[pain_kind]'][value=migraine][checked]"
    assert_select "input[name='episode[aura]'][type=checkbox][checked]"
    assert_select "input[name='episode[medication_ids][]'][value='#{medications(:ibuprofen).id}'][checked]"
    assert_select "input[name='episode[trigger_ids][]'][value='#{triggers(:stress).id}'][checked]"
    assert_select "input[value='400 mg']"
  end

  test "update adds and removes intakes but keeps the details of the ones that stay" do
    episode = episodes(:migraine_with_aura)

    patch episode_path(id: episode), params: { episode: {
      intensity: "9",
      medication_ids: [ medications(:ibuprofen).id, medications(:propranolol).id ]
    } }

    assert_redirected_to history_episodes_path(year: nil)
    episode.reload
    assert_equal 9, episode.intensity
    assert_equal [ medications(:ibuprofen).id, medications(:propranolol).id ].sort, episode.medication_intakes.map(&:medication_id).sort
    assert_equal "partial", episode.medication_intakes.find_by!(medication: medications(:ibuprofen)).effect
  end

  test "update can edit the dose, time and effect of an intake" do
    episode = episodes(:migraine_with_aura)
    intake = medication_intakes(:first_dose)

    patch episode_path(id: episode), params: { episode: {
      medication_ids: [ medications(:ibuprofen).id, medications(:paracetamol).id ],
      medication_intakes_attributes: { "0" => { id: intake.id, dose: "600 mg", taken_time: "09:15", effect: "good" } }
    } }

    intake.reload
    assert_equal "600 mg", intake.dose
    assert_equal "09:15", intake.taken_time.strftime("%H:%M")
    assert_equal "good", intake.effect
  end

  test "saving an episode that uses an archived medication keeps that medication" do
    episode = @user.episodes.create!(occurred_on: "2025-01-01", pain_kind: "migraine", intensity: 5)
    episode.medication_intakes.create!(medication: medications(:old_med))

    get edit_episode_path(id: episode)
    assert_select "input[name='episode[medication_ids][]'][value='#{medications(:old_med).id}'][checked]"

    patch episode_path(id: episode), params: { episode: { intensity: "6", medication_ids: [ medications(:old_med).id ] } }
    assert_equal [ medications(:old_med) ], episode.reload.medications.to_a
  end

  test "update with invalid data re-renders" do
    patch episode_path(id: episodes(:headache)), params: { episode: { pain_kind: "", aura: "0" } }
    assert_response :unprocessable_entity
    assert_equal "headache", episodes(:headache).reload.pain_kind
  end

  test "turning an aura into a migraine without intensity re-renders with usable chips" do
    patch episode_path(id: episodes(:aura_only)), params: { episode: { pain_kind: "migraine", aura: "1" } }

    assert_response :unprocessable_entity
    assert_select ".field_with_errors", count: 0
    # every chip input must stay the direct sibling of its label span, or peer-checked stops working
    assert_select "input[name='episode[intensity]'] + span", count: 10
    assert_select "input[name='episode[pain_kind]'] + span", count: 3
    assert_select "input[name='episode[pain_kind]'][value=migraine][checked]"
    assert_select "input[name='episode[intensity]'][checked]", count: 0
    assert_match(/Intensity can&#39;t be blank/, response.body)
  end

  test "validation errors are in French under /fr" do
    patch episode_path(id: episodes(:aura_only), locale: "fr"), params: { episode: { pain_kind: "migraine", aura: "1" } }

    assert_response :unprocessable_entity
    assert_match(/intensité doit être rempli/, response.body)
    assert_no_match(/can&#39;t be blank/, response.body)

    sign_in @user
    patch episode_path(id: episodes(:aura_only), locale: "fr"), params: { episode: { pain_kind: "", aura: "0" } }
    assert_match(/Indiquez une aura/, response.body)
  end

  test "the locale of one request never leaks into the next" do
    get episodes_path(locale: "fr")
    assert_equal :en, I18n.locale
  end

  test "cannot edit or delete another user's episode" do
    other = episodes(:other_users)
    get edit_episode_path(id: other)
    assert_response :not_found

    assert_no_difference "Episode.count" do
      delete episode_path(id: other)
    end
  end

  test "destroy removes the episode and its links" do
    assert_difference "Episode.count", -1 do
      assert_difference "MedicationIntake.count", -2 do
        delete episode_path(id: episodes(:migraine_with_aura))
      end
    end
  end

  # --- history / yearly -----------------------------------------------------

  test "deleting from a day-filtered history stays on that day while it still has episodes" do
    day = episodes(:migraine_with_aura).occurred_on # two episodes that day
    delete episode_path(id: episodes(:second_same_day), date: day.iso8601)

    assert_redirected_to history_episodes_path(date: day.iso8601)
  end

  test "deleting the last episode of a filtered day falls back to the year" do
    day = episodes(:headache).occurred_on
    delete episode_path(id: episodes(:headache), date: day.iso8601)

    assert_redirected_to history_episodes_path(year: day.year)
  end

  test "deleting keeps the year filter" do
    delete episode_path(id: episodes(:headache), year: "2026")
    assert_redirected_to history_episodes_path(year: "2026")
  end

  test "updating from a day-filtered history returns to that day" do
    day = episodes(:migraine_with_aura).occurred_on
    patch episode_path(id: episodes(:migraine_with_aura)), params: { date: day.iso8601, year: day.year.to_s, episode: { intensity: "8" } }

    assert_redirected_to history_episodes_path(year: day.year.to_s, date: day.iso8601)
  end

  test "history links carry the day filter to edit and delete" do
    day = episodes(:migraine_with_aura).occurred_on
    get history_episodes_path(date: day.iso8601)

    assert_select "a[href*='/edit'][href*='date=#{day.iso8601}']"
    assert_select "form[action*='date=#{day.iso8601}']"
  end

  test "the edit form keeps the day filter for cancel and save" do
    get edit_episode_path(id: episodes(:headache), date: "2026-10-23")

    assert_select "input[type=hidden][name=date][value='2026-10-23']"
    assert_select "a[href*='date=2026-10-23']", text: "Cancel"
  end

  test "a malformed date filter is dropped on redirect" do
    delete episode_path(id: episodes(:headache), date: "nonsense")
    assert_redirected_to history_episodes_path
  end

  test "history lists episodes with medications, triggers and notes" do
    get history_episodes_path

    assert_response :success
    assert_select "li", text: /Migraine with aura/
    assert_select "li", text: /Ibuprofen 400 mg/
    assert_select "li", text: /Stress/
    assert_select "li", text: /Aura without pain/
  end

  test "history can be filtered to one day" do
    day = episodes(:migraine_with_aura).occurred_on
    get history_episodes_path(date: day.iso8601)

    assert_select "ul > li", count: 2
  end

  test "history paginates past 20 episodes with working page links" do
    25.times { |i| @user.episodes.create!(occurred_on: Date.new(2024, 1, 1) + i, pain_kind: "headache", intensity: 3) }

    get history_episodes_path
    assert_response :success
    assert_select "nav[aria-label=Pagination] a[href*='page=2']"
    assert_select "nav[aria-label=Pagination] a[aria-label=Next]"

    get history_episodes_path(page: 2)
    assert_response :success
    assert_select "nav[aria-label=Pagination] a[aria-label=Previous]"
  end

  test "history ignores a malformed date filter" do
    get history_episodes_path(date: "nonsense")
    assert_response :success
  end

  test "yearly view renders" do
    get yearly_episodes_path(year: Date.current.year)
    assert_response :success
    assert_select "[data-month]", count: 12
  end

  test "a month outside the journal shows the current one" do
    current = Date.current.strftime("%Y-%m")
    [ "1-01", "1" + "0" * 400 + "-01", "1899-12", Date.current.next_month.strftime("%Y-%m") ].each do |month|
      get episodes_path(month: month)
      assert_response :success
      assert_select "section[data-month='#{current}']"
    end
  end

  test "the journal links neither past the current quarter nor before 1900" do
    get episodes_path
    assert_select "nav[aria-label=Quarters] a", text: "Next", count: 0
    assert_select "nav[aria-label=Months] a", text: "Next", count: 0

    get episodes_path(month: "1900-02")
    assert_select "nav[aria-label=Quarters] a", text: "Previous", count: 0
    assert_select "nav[aria-label=Months] a[href*='month=1900-01']"
    assert_select "nav[aria-label=Quarters] a[href*='month=1900-04']"
  end

  test "a year outside the journal shows the current one, without a link to the next" do
    [ "99999", "1899", (Date.current.year + 1).to_s ].each do |year|
      get yearly_episodes_path(year: year)
      assert_response :success
      assert_select "h1", text: Date.current.year.to_s
      assert_select "a[href*='year=#{Date.current.year + 1}']", count: 0
    end
  end

  # --- attacks over several days ---------------------------------------------

  def long_attack
    @user.episodes.create!(occurred_on: Date.current - 4, started_time: "20:00", duration_minutes: 2 * 24 * 60, pain_kind: "migraine", intensity: 6)
  end

  test "an attack over several days shows on each of its days, and the day opens it" do
    attack = long_attack
    second = attack.occurred_on + 1
    get episodes_path(month: second.strftime("%Y-%m"))

    (attack.occurred_on..attack.occurred_on + 2).select { |d| d.month == second.month }.each do |date|
      assert_select "li[data-date='#{date.iso8601}'] [data-attribute=type]", text: /M/
      assert_select "li[data-date='#{date.iso8601}'] a[href*='history'][href*='date=#{date.iso8601}']"
    end

    get history_episodes_path(date: second.iso8601)
    assert_select "a[href*='/episodes/#{attack.id}/edit']"
  end

  test "deleting an attack from one of its later days falls back to the year once the day is empty" do
    attack = long_attack
    second = attack.occurred_on + 1
    @user.episodes.where(occurred_on: second).where.not(id: attack.id).destroy_all

    delete episode_path(id: attack, date: second.iso8601)
    assert_redirected_to history_episodes_path(year: second.year)
  end

  test "the doses of an attack over several days say which day, and it can be changed" do
    attack = long_attack
    intake = attack.medication_intakes.create!(medication: medications(:ibuprofen), taken_time: "09:00", taken_day_offset: 1)

    get edit_episode_path(id: attack)
    assert_select "select[name='episode[medication_intakes_attributes][0][taken_day_offset]'] option", count: 3
    assert_select "select[name='episode[medication_intakes_attributes][0][taken_day_offset]'] option[selected][value='1']"

    patch episode_path(id: attack), params: { episode: { medication_ids: [ medications(:ibuprofen).id ],
                                                         medication_intakes_attributes: { "0" => { id: intake.id, taken_day_offset: "2" } } } }
    assert_equal attack.occurred_on + 2, intake.reload.taken_on
  end

  test "the doses of a one-day attack have no day to choose" do
    get edit_episode_path(id: episodes(:migraine_with_aura))
    assert_select "select[name*='taken_day_offset']", count: 0
  end
end
