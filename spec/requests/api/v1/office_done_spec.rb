require "rails_helper"

# V7-A3: the office marks a Missed or Assigned After Start run Completed, and back.
RSpec.describe "Completed switch by the office" do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:, name: "Marcus Lim") }
  let(:day) { Date.new(2026, 11, 5) }
  let(:eric) { within_tenant(company) { create(:driver, name: "Eric Pang") } }
  let(:bus) { within_tenant(company) { create(:vehicle) } }

  before do
    travel_to Time.zone.local(2026, 11, 5, 6, 0)
    sign_in_as(user)
  end

  def make_run(start: 540, driver: eric)
    within_tenant(company) do
      trip = create(:trip, starts_on: day, start_time: start, end_time: start + 45)
      trip.vehicle_slots.create!(slot_no: 1, vehicle: bus)
      Occurrences::Sync.call(trips: [ trip ])
      TripOccurrence.find_by!(trip_id: trip.id, date: day).tap { it.update_columns(driver_id: driver.id) }
    end
  end

  def missed_run
    make_run.tap do
      travel_to Time.zone.local(2026, 11, 5, 11, 30)
      within_tenant(company) { Occurrences::Complete.call }
    end
  end

  def switch(occ, done, **params) = patch(office_done_api_v1_occurrence_path(occ), params: { done:, **params }, as: :json)
  def reload(occ) = within_tenant(company) { TripOccurrence.find(occ.id) }
  def pay(occ) = within_tenant(company) { Pay::DriverMonth.status(reload(occ), Time.current) }

  it "marks a Missed run Completed, counts it for pay, and puts it back" do
    occ = missed_run
    expect(pay(occ)).to eq("missed")

    get api_v1_occurrence_path(occ)
    expect(json[:data]).to include(office_done: nil, can_office_done: true)

    switch(occ, true, lock_version: reload(occ).lock_version)
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to include(status: "completed", grid_status: "done", completed_via: "office", can_office_done: true)
    expect(json.dig(:data, :office_done)).to include(by: "Marcus Lim", at: be_present)
    expect(pay(occ)).to eq("completed")
    expect(reload(occ).finished_at).to be_nil
    expect(within_tenant(company) { reload(occ).audits.last.user }).to eq(user)

    switch(occ, false)
    expect(json[:data]).to include(status: "missed", office_done: nil, completed_via: nil, ended_at: nil)
    expect(pay(occ)).to eq("missed")
    expect(reload(occ).overridden_fields).not_to include("status")
  end

  it "shows an Assigned After Start run as such in Earnings and goes back to it" do
    travel_to Time.zone.local(2026, 11, 5, 10, 0)
    occ = make_run
    expect([ occ.after_start?, pay(occ) ]).to eq([ true, "after" ])

    patch end_api_v1_occurrence_path(occ), as: :json
    expect(json.dig(:error, :message)).to include("mark it Completed")

    switch(occ, true)
    expect(json[:data]).to include(status: "completed", assigned_after_start: true)
    switch(occ, false)
    expect(json[:data]).to include(status: "scheduled", grid_status: "after")
  end

  it "refuses other runs, a repeat, a confirmed pay month and a stale version" do
    upcoming = make_run(start: 900)
    switch(upcoming, true)
    expect(json.dig(:error, :message)).to include("Only a Missed, Not Started or Assigned After Start run")
    switch(upcoming, false)
    expect(response).to have_http_status(:unprocessable_content)

    occ = missed_run
    switch(occ, true, lock_version: reload(occ).lock_version + 1)
    expect(response).to have_http_status(:conflict)

    switch(occ, true)
    switch(occ, true)
    expect(json.dig(:error, :message)).to eq("This run is already marked Completed. Reload the Scheduler to see it")

    within_tenant(company) { DriverPayMonth.create!(company_id: company.id, driver: eric, month: day.beginning_of_month, total: 0, trips: 0, runs_count: 0, confirmed_by: user, confirmed_at: Time.current) }
    switch(occ, false)
    expect(json.dig(:error, :message)).to include("Driver pay for November 2026 is confirmed")
  end

  it "tells the Driver app who marked it" do
    occ = missed_run
    switch(occ, true)
    card = within_tenant(company) do
      run = TripOccurrence.includes(DriverApp::Runs::INCLUDES).find(occ.id)
      DriverApp::RunList.new(member: eric, runs: [ run ]).card(run)
    end
    expect(card).to include(status: "ended", ended_at: nil)
    expect(card[:office_done]).to include(by: "Marcus Lim", at: be_present)
  end

  it "clears the mark when the run is cancelled" do
    occ = missed_run
    switch(occ, true)
    patch cancel_api_v1_occurrence_path(occ), as: :json
    expect(reload(occ)).to have_attributes(status: "cancelled", completed_via: nil, ended_at: nil, ended_by: nil)
  end

  it "needs the Scheduler permission, never Convoy Admin" do
    occ = missed_run
    expect(TripOccurrencePolicy.new(create(:user, :convoy_admin), occ).office_done?).to be(false)
    sign_in_as(create(:user, company:, permissions: []))
    get api_v1_occurrence_path(occ)
    expect(json.dig(:data, :can_office_done)).to be(false)
    switch(occ, true)
    expect(response).to have_http_status(:forbidden)
    sign_in_as(create(:user, company:, permissions: %w[vehicles]))
    switch(occ, true)
    expect(response).to have_http_status(:ok)
  end
end
