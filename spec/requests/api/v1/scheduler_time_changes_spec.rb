require "rails_helper"

# V4-C4: This Date Only on School Bus route runs, the guards on a time change, and the versions Undo / Redo rely on.
RSpec.describe "Scheduler time changes for one date" do
  let(:company) { create(:company) }
  let!(:f) do
    within_tenant(company) do
      kumar = create(:driver, name: "Kumar")
      a = create(:vehicle, plate: "PD6604E", seats: 40)
      a.driver_schedules.create!(driver: kumar, starts_on: Date.new(2026, 10, 1))
      b = create(:vehicle, plate: "PD1125G", seats: 13)
      school = School.create!(name: "St. Stephen's School", short_name: "SSS")
      plan = school.plans.create!(name: "Term 4 AM", session: "am", effective_from: Date.new(2026, 10, 1))
      route = plan.routes.create!(number: 1, label: "AM 1", start_time: "06:30", end_time: "07:20", riders_count: 23)
      route.stops.create!(position: 0, name: "Blk 101 Bedok North", scheduled_time: "06:30", riders_count: 12)
      route.stops.create!(position: 1, name: "Blk 205 Tampines", scheduled_time: "06:50", riders_count: 11)
      route.vehicle_changes.create!(vehicle: a, effective_from: Date.new(2026, 10, 1))
      { a:, b:, kumar:, route:, client: create(:client, name: "Google"), type: create(:vehicle_type) }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 2, 5, 0)
    within_tenant(company) { Occurrences::Sync.call(routes: [ f[:route] ]) }
    sign_in_as(create(:user, company:))
  end

  def route_run(date)
    get api_v1_occurrences_path, params: { date: }
    json[:data].find { |o| o[:school_route_id] == f[:route].id }
  end

  def create_trip(**attrs)
    post api_v1_trips_path, params: { trip: {
      kind: "ad_hoc", client_id: f[:client].id, starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      start_time: "08:00", end_time: "09:00", pax: 10,
      stops_attributes: [ { position: 0, name: "A", use: "pu" }, { position: 1, name: "B", use: "do" } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: f[:type].id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: f[:b].id } ]
    }.merge(attrs) }, as: :json
    expect(response).to have_http_status(:created), json.inspect
    json.dig(:data, :id)
  end

  def trip_run(trip_id, date)
    get api_v1_occurrences_path, params: { trip_id:, date: }
    json[:data].first
  end

  def change_time(occ, **params)
    patch time_api_v1_occurrence_path(occ[:id]), params: { lock_version: occ[:lock_version], **params }, as: :json
  end

  describe "School Bus route run, This Date Only" do
    it "moves the run and every stop, keeps it through Sync, and goes back to the usual time" do
      occ = route_run("2026-11-04")
      change_time(occ, scope: "today", start_time: "06:15")
      expect(response).to have_http_status(:ok), json.inspect
      expect(json[:data]).to include(start_time: "06:15", end_time: "07:05", shift_minutes: -15, lock_version: occ[:lock_version] + 1)
      expect(json.dig(:data, :route_stops).pluck(:time)).to eq(%w[06:15 06:35 07:05]) # the school last (AM)
      expect(json.dig(:data, :route, :stops).pluck(:time)).to eq(%w[06:15 06:35])

      # The Driver app, Live Map, Trip History read Occurrences::Stops.
      within_tenant(company) do
        run = TripOccurrence.find(occ[:id])
        expect(Occurrences::Stops.detailed(run).pluck(:planned_time)).to eq(%w[06:15 06:35 07:05])
        expect(Occurrences::Stops.planned(run).pluck(:planned_minute)).to eq([ 375, 395 ])

        Occurrences::Sync.call(routes: [ f[:route] ])
        expect(run.reload).to have_attributes(start_time: 375, shift_minutes: -15, overridden_fields: [ "shift_minutes" ])
        expect(run.lock_version).to eq(occ[:lock_version] + 1) # nothing really changed: the version an Undo holds still works
        expect(Occurrences::Verify.call).to be_empty
      end
      # The other days and the route plan keep the usual times.
      expect(route_run("2026-11-05")).to include(start_time: "06:30", shift_minutes: 0)
      within_tenant(company) { expect(f[:route].stops.reload.map(&:scheduled_time_hm)).to eq(%w[06:30 06:50]) }

      occ = route_run("2026-11-04")
      change_time(occ, scope: "reset")
      expect(json[:data]).to include(start_time: "06:30", shift_minutes: 0, overridden_fields: [])
      expect(json.dig(:data, :route_stops).pluck(:time)).to eq(%w[06:30 06:50 07:20])
    end

    it "keeps Every Run From for Scheduler trips only" do
      change_time(route_run("2026-11-04"), scope: "from_here", start_time: "06:15")
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("School Bus route times are changed in School Bus, not here")
    end
  end

  describe "guards" do
    it "re-times a cancelled run, which stays cancelled (V8-A3)" do
      occ = route_run("2026-11-04")
      patch cancel_api_v1_occurrence_path(occ[:id]), params: { lock_version: occ[:lock_version] }, as: :json
      change_time(json[:data], scope: "today", start_time: "06:15")
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(status: "cancelled", start_time: "06:15")
    end

    it "refuses a run that has started (by the clock or in the Driver app)" do
      occ = route_run("2026-11-02")
      travel_to Time.zone.local(2026, 11, 2, 6, 31)
      change_time(occ, scope: "today", start_time: "06:45")
      expect(json.dig(:error, :message)).to eq("This run has started, so its time cannot be changed")

      occ = route_run("2026-11-03")
      within_tenant(company) { TripOccurrence.find(occ[:id]).update_columns(started_at: Time.current) }
      change_time(occ, scope: "today", start_time: "06:45")
      expect(json.dig(:error, :message)).to eq("This run has started, so its time cannot be changed")
    end

    it "refuses both parts of a handover" do
      id = create_trip
      occ = trip_run(id, "2026-11-04")
      post api_v1_replacements_path, params: { occurrence_id: occ[:id], replacement: { kind: "hand", vehicle_id: f[:a].id, handover_stop: "Clementi",
                                                                                         handover_time: "08:20", pay_split: "split", original_share: 60 } }, as: :json
      expect(response).to have_http_status(:created), json.inspect
      get api_v1_occurrences_path, params: { trip_id: id, date: "2026-11-04" }
      expect(json[:data].pluck(:part)).to contain_exactly(1, 2)
      json[:data].each do |part|
        change_time(part, scope: "today", start_time: "08:10")
        expect(json.dig(:error, :message)).to eq("This run is part of a handover. Remove the handover first")
      end
    end

    it "says when a run is already at its usual time" do
      change_time(route_run("2026-11-04"), scope: "reset")
      expect(json.dig(:error, :message)).to eq("This run is already at its usual time")
    end
  end

  describe "Every Run From on a later run" do
    it "keeps one revision per date: a second change replaces it, and changing back removes it" do
      id = create_trip
      change_time(trip_run(id, "2026-11-05"), scope: "from_here", start_time: "08:30")
      expect(json[:data]).to include(start_time: "08:30")
      change_time(json[:data], scope: "from_here", start_time: "08:45")
      expect(json[:data]).to include(start_time: "08:45")
      dated = -> { within_tenant(company) { TripRevision.where(trip_id: id).order(:valid_from).pluck(:valid_from, :start_time) } }
      expect(dated.call).to eq([ [ Date.new(2026, 11, 2), 480 ], [ Date.new(2026, 11, 5), 525 ] ])

      change_time(json[:data], scope: "from_here", start_time: "08:00") # the Undo
      expect(json[:data]).to include(start_time: "08:00", shift_minutes: 0)
      expect(dated.call).to eq([ [ Date.new(2026, 11, 2), 480 ] ])
      expect(trip_run(id, "2026-11-09")).to include(start_time: "08:00")
    end
  end

  describe "versions for Undo / Redo" do
    it "keeps the version when the clock marks a run Missed" do
      occ = route_run("2026-11-02")
      travel_to Time.zone.local(2026, 11, 2, 12, 0) # a School Bus route nobody started: Missed (V8-A2 Q3)
      within_tenant(company) do
        expect(Occurrences::Complete.call).to be_positive
        expect(TripOccurrence.find(occ[:id])).to have_attributes(status: "missed", lock_version: occ[:lock_version])
      end
    end

    it "checks the version on a School Bus route drop" do
      occ = route_run("2026-11-04")
      change_time(occ, scope: "today", start_time: "06:15")
      post move_api_v1_occurrence_path(occ[:id]), params: { vehicle_id: f[:b].id, scope: "one", lock_version: occ[:lock_version] }, as: :json
      expect(response).to have_http_status(:conflict)

      post move_api_v1_occurrence_path(occ[:id]), params: { vehicle_id: f[:b].id, scope: "one", lock_version: occ[:lock_version] + 1 }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json[:data].first).to include(plate: "PD1125G")
      expect(json[:data].first[:lock_version]).to be > occ[:lock_version] + 1
    end

    it "answers the run's new version after Replace, and checks it when the replacement is removed (Undo)" do
      id = create_trip
      occ = trip_run(id, "2026-11-04")
      post api_v1_replacements_path, params: { occurrence_id: occ[:id], lock_version: occ[:lock_version],
                                               replacement: { kind: "drv", driver_name: "Ah Kow", driver_phone: "91112222" } }, as: :json
      expect(response).to have_http_status(:created)
      rep_id = json.dig(:data, :id)
      after = json.dig(:meta, :occurrence)
      expect(after).to include(id: occ[:id], lock_version: occ[:lock_version] + 1)

      post api_v1_replacements_path, params: { occurrence_id: occ[:id], lock_version: occ[:lock_version],
                                               replacement: { kind: "drv", driver_name: "Ah Seng", driver_phone: "91113333" } }, as: :json
      expect(response).to have_http_status(:conflict)

      delete api_v1_replacement_path(rep_id), params: { occurrence_id: occ[:id], lock_version: occ[:lock_version] }, as: :json
      expect(response).to have_http_status(:conflict)
      delete api_v1_replacement_path(rep_id), params: { occurrence_id: occ[:id], lock_version: after[:lock_version] }, as: :json
      expect(response).to have_http_status(:ok)
      expect(json.dig(:meta, :occurrence)).to include(id: occ[:id], lock_version: after[:lock_version] + 1)
      expect(trip_run(id, "2026-11-04")).to include(replacement_id: nil, lock_version: after[:lock_version] + 1)
    end
  end
end
