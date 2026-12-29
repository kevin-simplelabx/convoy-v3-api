require "rails_helper"

# School Bus › Set Up School Bus (V7-K1): the starting answers (MOE calendar), step 1 creates the school, each Next saves
# and locks into the Year Setup tables, steps 3 / 5 / 6 wait for the calendar, Close / Hide This, Continue Setup data,
# Bills Sent for the first school only, Hand Over to an Adult, and the route rules new route plans start from.
RSpec.describe "School Bus setup wizard" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let(:admin) { create(:user, company:, permissions: %w[schools plans finance]) }

  before do
    travel_to Time.zone.local(2026, 12, 23, 9, 0)
    fake_one_map.add("455789", 1.3138, 103.9283, "20 Siglap View")
    within_tenant(company) { PublicHoliday.create!(date: "2027-03-26", name: "Good Friday") }
  end

  def wizard_of(school_id) = within_tenant(company) { SchoolSetupWizard.find_by!(school_id:) }
  def school_step(id, n, answers = {}, skip: false) = put step_api_v1_school_wizard_path(id, n), params: { answers:, skip: }, as: :json

  it "starts from the MOE calendar and works the sign-up dates out" do
    sign_in_as(admin)
    get setup_defaults_api_v1_schools_path
    data = json[:data]
    expect(data[:answers]).to include(calendar: "moe", year: 2027, label: "Term", sections: [ "pri" ], max_ride_minutes: 45, free_seats_pct: 10,
                                      handover_levels: %w[P1 P2], due: "b14", bill_days_before: 7, payer: "distance")
    expect(data.dig(:answers, :terms)).to eq([ { starts_on: "2027-01-04", ends_on: "2027-03-12" }, { starts_on: "2027-03-22", ends_on: "2027-05-28" },
                                              { starts_on: "2027-06-28", ends_on: "2027-09-03" }, { starts_on: "2027-09-13", ends_on: "2027-11-19" } ])
    expect(data.dig(:answers, :holidays).map { it[:name] }).to include("Good Friday", "Youth Day Holiday", "Teachers' Day")
    # Sign-up would close before it opens a week: two weeks open, service from the Monday a week after.
    expect(data[:answers].slice(:opens_on, :closes_on, :service_starts_on)).to eq(opens_on: "2026-12-30", closes_on: "2027-01-13", service_starts_on: "2027-01-25")
    expect(data[:moe_calendars].map { it[:year] }).to eq([ 2026, 2027 ])
    expect(data[:bills_sent]).to eq(draft_days: 7, start_rule: "prorate", editable: true)

    get setup_defaults_api_v1_schools_path, params: { first_day: "2027-03-01" }
    expect(json.dig(:data, :answers).slice(:opens_on, :closes_on, :service_starts_on)).to eq(opens_on: "2026-12-30", closes_on: "2027-02-08", service_starts_on: "2027-03-01")
  end

  it "gives a working school when Next is pressed all the way" do
    sign_in_as(admin)
    post wizard_api_v1_schools_path, params: { answers: { name: "Opera Estate Primary", postal: "455789", bus_bay: "Gate 2", contact_email: "office@oeps.example" } }, as: :json
    expect(response).to have_http_status(:created)
    id = json.dig(:data, :school_id)
    expect(json[:data]).to include(step: 2, next_step: 2, done_steps: [ 1 ], saved_steps: [ 1 ], warning: nil, can_money: true)

    (2..6).each { school_step(id, it) }
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to include(next_step: 7, done_steps: [ 1, 2, 3, 4, 5, 6 ], saved_steps: [ 1, 2, 3, 4, 5, 6 ], finished: true, year: "2027")

    within_tenant(company) do
      school = School.find(id)
      expect(school.slice(:name, :postal, :address)).to eq("name" => "Opera Estate Primary", "postal" => "455789", "address" => "20 Siglap View")
      expect(school.levels.map(&:name)).to eq(%w[P1 P2 P3 P4 P5 P6])
      expect(school.levels.last.final).to be(true)
      expect(school.bus_bay.name).to eq("Gate 2")
      year = school.academic_years.sole
      expect([ year.key, year.structure, year.terms.size, year.operating_days ]).to eq([ "2027", "term", 4, [ 1, 2, 3, 4, 5 ] ])
      expect(year.holidays.map(&:name)).to include("Good Friday")
      expect(year.bus_sessions.map { [ it.name, it.direction, it.service, it.max_journey_minutes, it.arrive_from_hm, it.arrive_to_hm, it.depart_hm ] })
        .to eq([ [ "Morning", "to_school", "d2d", 45, "07:00", "07:20", nil ], [ "Afternoon", "to_home", "d2d", 45, "13:15", "13:35", "13:45" ] ])
      expect(school.attendant_policy.slice(:needs, :provided_by, :handover_adult, :handover_levels))
        .to eq("needs" => "statutory", "provided_by" => "us", "handover_adult" => true, "handover_levels" => %w[P1 P2])
      expect(school.route_rule.slice(:max_ride_minutes, :free_seats_pct)).to eq("max_ride_minutes" => 45, "free_seats_pct" => 10)
      table = year.fare_table
      expect(table.slice(:payer, :cycle, :distribution, :one_way_type)).to eq("payer" => "parents", "cycle" => "month", "distribution" => "bill", "one_way_type" => "custom")
      expect(table.months).to eq([ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 ])
      expect(table.tiers.map { [ it.max_km&.to_i, it.fare.to_i, it.one_way_fare.to_i ] }).to eq([ [ 2, 150, 95 ], [ 4, 180, 115 ], [ 6, 210, 135 ], [ nil, 240, 155 ] ])
      policy = school.policy_versions.sole
      expect(policy.slice(:version, :effective_on, :due_rule, :due_days_before, :withdrawal_notice))
        .to eq("version" => 1, "effective_on" => Date.new(2026, 12, 23), "due_rule" => "before", "due_days_before" => 14, "withdrawal_notice" => 1)
      reg = year.registration
      expect(reg.slice(:status, :renew_from, :renew_to, :general_from, :general_to, :service_starts_on, :auto_renew)).to eq(
        "status" => "draft", "renew_from" => Date.new(2026, 12, 23), "renew_to" => Date.new(2026, 12, 29), "general_from" => Date.new(2026, 12, 30),
        "general_to" => Date.new(2027, 1, 13), "service_starts_on" => Date.new(2027, 1, 25), "auto_renew" => true
      )
      expect(FinanceSetting.current.school_bill_draft_days).to eq(7)
      expect(SchoolSetup::Steps.new(year).call[:steps].first(6).map { it[:done] }).to all(be(true))
    end

    # Back to Bus Requirements: written again (its lock lifted), and the bus sessions follow the new ride time.
    school_step(id, 4, { max_ride_minutes: 60, door_to_door: false, handover_adult: false })
    expect(response).to have_http_status(:ok)
    within_tenant(company) do
      school = School.find(id)
      expect(school.academic_years.sole.bus_sessions.map { [ it.service, it.max_journey_minutes ] }).to eq([ [ "p2p", 60 ], [ "p2p", 60 ] ])
      expect(school.attendant_policy.handover_adult).to be(false)
    end

    get api_v1_schools_path
    expect(json[:data].sole[:setup_wizard]).to eq(step: 5, done: 6, total: 6, finished: true, hidden: false)
  end

  # API-ISSUES #53: a school added by mistake is deleted with its whole setup; refused once it has riders, plans, bills...
  it "deletes a school made by mistake, not one in use" do
    sign_in_as(admin)
    post wizard_api_v1_schools_path, params: { answers: { name: "ZZ Wizard Test School", postal: "455789", bus_bay: "Gate 2" } }, as: :json
    id = json.dig(:data, :school_id)
    (2..6).each { school_step(id, it) }

    sign_in_as(create(:user, company:, permissions: %w[plans]))
    delete api_v1_school_path(id)
    expect(response).to have_http_status(:forbidden)

    sign_in_as(admin)
    within_tenant(company) { School.find(id).riders.create!(rid: "R1", name: "Tan Wei Ling", postal: "455789") }
    delete api_v1_school_path(id)
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error]).to include(code: "in_use", message: "ZZ Wizard Test School has riders, so it cannot be deleted. Use Hide This to hide its setup instead")
    expect(json.dig(:error, :details, :uses)).to eq([ "riders" ])

    within_tenant(company) { School.find(id).riders.delete_all }
    delete api_v1_school_path(id)
    expect(response).to have_http_status(:no_content)
    within_tenant(company) do
      expect(School.exists?(id)).to be(false)
      expect([ AcademicYear, SchoolLevel, SchoolSetupWizard, SchoolPolicyVersion, SchoolBusBay ].map { it.where(school_id: id).count }).to all(eq(0))
    end
    expect(DirectorySchool.find_by!(name: "ZZ Wizard Test School")).to be_discarded
  end

  it "keeps the times, fares and sign-up until the calendar is done, and writes them then" do
    sign_in_as(admin)
    post wizard_api_v1_schools_path, params: { answers: { name: "Riverside Primary", postal: "999999" } }, as: :json
    id = json.dig(:data, :school_id)
    expect(json.dig(:data, :warning)).to eq("The postal code was not found on the map. Check it later in Schools")
    expect(within_tenant(company) { School.find(id).lat }).to be_nil

    school_step(id, 2, skip: true)
    expect(json[:data]).to include(next_step: 3, done_steps: [ 1 ])
    school_step(id, 3, { sessions: [ { kind: "school", name: "Morning", arrive_from: "07:00", arrive_to: "07:20", days: [ 1, 2, 3, 4, 5 ] },
                                     { kind: "cca", name: "CCA", leave: "16:30", days: [ 2, 4 ] } ] })
    school_step(id, 4)
    school_step(id, 5, { payer: "one_price", one_price: { fare: 200, one_way_fare: 120 }, different_stops: "two_one_way" })
    school_step(id, 6)
    expect(json[:data]).to include(done_steps: [ 1, 3, 4, 5, 6 ], saved_steps: [ 1, 4 ], finished: false, step: 2)
    expect(json.dig(:data, :steps).select { it[:waiting_for_calendar] }.map { it[:number] }).to eq([ 3, 5, 6 ])

    school_step(id, 2, { label: "Semester", terms: [ { starts_on: "2027-01-04", ends_on: "2027-05-28" }, { starts_on: "2027-06-28", ends_on: "2027-11-19" } ], holidays: [] })
    expect(json[:data]).to include(saved_steps: [ 1, 2, 3, 4, 5, 6 ], finished: true)
    within_tenant(company) do
      year = School.find(id).academic_years.sole
      expect([ year.structure, year.terms.size ]).to eq([ "semester", 2 ])
      expect(year.bus_sessions.map { [ it.name, it.cca, it.service, it.dismissal_hm, it.depart_hm ] }).to eq([ [ "Morning", false, "d2d", nil, nil ], [ "CCA", true, "p2p", "16:15", "16:30" ] ])
      expect(year.fare_table.tiers.map { [ it.max_km, it.fare.to_i, it.one_way_fare.to_i ] }).to eq([ [ nil, 200, 120 ] ])
      expect(year.fare_table.different_stops).to eq("two_one_way")
    end
  end

  it "checks each step and never writes a step whose lock was set elsewhere" do
    sign_in_as(admin)
    post wizard_api_v1_schools_path, params: { answers: { name: "" } }, as: :json
    expect(json[:error]).to include(message: "Enter the school name", details: { step: 1 })
    post wizard_api_v1_schools_path, params: { answers: { name: "Opera Estate Primary", sections: [] } }, as: :json
    expect(json.dig(:error, :message)).to eq("Pick the levels this school teaches")
    expect(within_tenant(company) { School.count }).to eq(0)

    post wizard_api_v1_schools_path, params: { answers: { name: "Opera Estate Primary" } }, as: :json
    id = json.dig(:data, :school_id)
    school_step(id, 2, { label: "Term", terms: [ { starts_on: "2027-01-04", ends_on: "2027-05-28" }, { starts_on: "2027-06-28", ends_on: "2027-11-19" } ] })
    expect(json.dig(:error, :message)).to eq("A term calendar has 3 or 4 terms, not 2")
    school_step(id, 4, { max_ride_minutes: 5 })
    expect(json.dig(:error, :message)).to eq("The longest ride is between 10 and 180 minutes")
    school_step(id, 6, { opens_on: "2026-12-23" })
    expect(json.dig(:error, :message)).to eq("Sign-up opens tomorrow at the earliest. Pick a later date")
    school_step(id, 1, skip: true)
    expect(json.dig(:error, :message)).to eq("The School step cannot be skipped. Fill it in")

    # Attendant Rules locked by someone else on Year Setup: Next refuses instead of overwriting it.
    within_tenant(company) do
      school = School.find(id)
      school.create_attendant_policy!(needs: "all", provided_by: "operator")
      SchoolSetup.lock!(school:, section: :attendants, user: admin)
    end
    school_step(id, 4)
    expect(json.dig(:error, :message)).to eq("Attendant Rules is locked. Unlock to edit")
  end

  it "closes, hides and needs the right permissions" do
    sign_in_as(create(:user, company:, permissions: %w[schools]))
    post wizard_api_v1_schools_path, params: { answers: { name: "Opera Estate Primary", postal: "455789" } }, as: :json
    id = json.dig(:data, :school_id)
    expect(json.dig(:data, :can_money)).to be(false)
    school_step(id, 5)
    expect(response).to have_http_status(:forbidden)
    school_step(id, 5, skip: true)
    expect(response).to have_http_status(:ok)

    patch api_v1_school_wizard_path(id), params: { step: 3, answers: { max_ride_minutes: 999 } }, as: :json
    expect(json[:data]).to include(step: 3)
    expect(json.dig(:data, :answers, :max_ride_minutes)).to eq(999)
    patch api_v1_school_wizard_path(id), params: { hidden: true }, as: :json
    expect(json.dig(:data, :hidden)).to be(true)
    get api_v1_school_dashboard_path(id)
    expect(json.dig(:data, :setup_wizard)).to eq(step: 3, done: 1, total: 6, finished: false, hidden: true)

    sign_in_as(create(:user, company:, permissions: %w[plans]))
    get api_v1_school_wizard_path(id)
    expect(response).to have_http_status(:ok)
    patch api_v1_school_wizard_path(id), params: { hidden: false }, as: :json
    expect(response).to have_http_status(:forbidden)
    post wizard_api_v1_schools_path, params: { answers: { name: "X" } }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it "sets Bills Sent for the first school only" do
    sign_in_as(admin)
    within_tenant(company) { School.create!(name: "Nanyang Primary") }
    post wizard_api_v1_schools_path, params: { answers: { name: "Opera Estate Primary", postal: "455789" } }, as: :json
    id = json.dig(:data, :school_id)
    expect(json.dig(:data, :bills_sent, :editable)).to be(false)
    (2..5).each { school_step(id, it) }
    school_step(id, 6, { bill_days_before: 21 })
    expect(json.dig(:data, :finished)).to be(true)
    expect(within_tenant(company) { FinanceSetting.current.school_bill_draft_days }).to eq(7)
  end

  it "saves Hand Over to an Adult on Attendant Rules and starts route plans from the route rules" do
    sign_in_as(admin)
    post wizard_api_v1_schools_path, params: { answers: { name: "Opera Estate Primary", postal: "455789" } }, as: :json
    id = json.dig(:data, :school_id)
    school_step(id, 4, { max_ride_minutes: 40, free_seats_pct: 20 })

    get api_v1_school_bus_attendants_path(id)
    expect(json[:data]).to include(handover_adult: true, handover_levels: %w[P1 P2], levels: %w[P1 P2 P3 P4 P5 P6])
    post unlock_api_v1_school_path(id), params: { section: "attendants" }
    put api_v1_school_bus_attendants_path(id), params: { handover_adult: true, handover_levels: [] }, as: :json
    expect(json.dig(:error, :message)).to eq("Pick the levels handed over to an adult")
    put api_v1_school_bus_attendants_path(id), params: { handover_adult: true, handover_levels: %w[P3 Nope P1] }, as: :json
    expect(json[:data]).to include(handover_adult: true, handover_levels: %w[P1 P3])

    get api_v1_routing_settings_path, params: { school_id: id }
    expect(json.dig(:data, :route_rule)).to eq(max_ride_minutes: 40, free_seats_pct: 20)
    expect(json.dig(:data, :school_params)).to include(hardCap: 40, targetCap: 34, headroom: 0.2)

    within_tenant(company) { RoutingSetting.create!(params: { "hardCap" => 70 }) }
    get api_v1_routing_settings_path, params: { school_id: id }
    expect(json.dig(:data, :school_params)).to eq(hardCap: 70)
  end

  it "reads an uploaded school calendar for review and changes nothing else" do
    sign_in_as(admin)
    fake_claude.reply = { is_calendar: true, label: "Term", terms: [ { starts_on: "2027-01-04", ends_on: "2027-03-12" } ],
                          holidays: [ { name: "Good Friday", starts_on: "2027-03-26", ends_on: "" } ] }
    expect do
      perform_enqueued_jobs { post api_v1_document_reads_path, params: { kind: "school_calendar", file: fixture_file_upload("sample.pdf", "application/pdf") } }
    end.not_to change { within_tenant(company) { [ School.count, AcademicYear.count ] } }
    expect(response).to have_http_status(:accepted)

    get api_v1_document_read_path(json.dig(:data, :id))
    expect(json[:data]).to include(kind: "school_calendar", status: "done")
    expect(json.dig(:data, :result)).to eq(label: "Term", year: 2027, terms: [ { starts_on: "2027-01-04", ends_on: "2027-03-12" } ],
                                           holidays: [ { name: "Good Friday", starts_on: "2027-03-26", ends_on: "2027-03-26" } ])
  end
end
