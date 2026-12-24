require "rails_helper"

# Dashboard: all schools (V7-C3): Riders by School (schs) and the by_school lines of schreq / coll, in one call, for the
# schools the person may open only. Bullet is on: no query per school.
RSpec.describe "Dashboard all schools" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:) }

  before { travel_to Time.zone.local(2026, 11, 2, 8, 30) }

  def widgets = json.dig(:data, :widgets)

  def rider(school, rid, dataset: nil, **attrs)
    SchoolRider.new(school:, rid:, name: "Rider #{rid}", postal: "520101", name_order: "first", rider_dataset: dataset, **attrs).save!(validate: false)
  end

  def build_schools
    within_tenant(company) do
      a = School.create!(name: "Alpha School")
      b = School.create!(name: "Beta School")
      old = RiderDataset.create!(school: a, effective_from: Date.new(2026, 1, 1), file_name: "old.xlsx")
      now = RiderDataset.create!(school: a, effective_from: Date.new(2026, 10, 1), file_name: "now.xlsx")
      rider(a, "A1", dataset: old)
      rider(a, "A2", dataset: now)
      rider(a, "A3", dataset: now)
      rider(a, "A4") # added by hand
      rider(b, "B1")
      plan = SchoolPlan.create!(school: a, name: "AM Plan", session: "am", effective_from: Date.new(2026, 10, 1),
                                unassigned: [ { "gid" => "g1", "riders" => %w[r1], "n" => 1 } ])
      SchoolRoute.new(plan:, number: 1, label: "R1", start_time: 420, end_time: 480, riders_count: 3, vias: []).save!(validate: false)
      [ a, b ]
    end
  end

  it "answers a summary per school, with counts by school on schreq and coll" do
    a, b = build_schools
    sign_in_as(admin)
    get api_v1_dashboard_path, params: { widgets: %w[schs schreq coll schplan] }

    expect(response).to have_http_status(:ok)
    expect(widgets[:schs]).to include(riders: 4, schools: 2, routes: 1, without_bus: 1, not_on_route: 1, requests: 0)
    rows = widgets[:schs][:by_school]
    expect(rows.map { it[:school] }).to eq([ { id: a.id, name: "Alpha School" }, { id: b.id, name: "Beta School" } ])
    expect(rows.first).to include(riders: 3, routes: 1, without_bus: 1, not_on_route: 1, requests: 0)
    expect(rows.last).to include(riders: 1, routes: 0, without_bus: 0)
    expect(rows.first[:owed]).to include(outstanding: 0.to_d.to_s, overdue_bills: 0)
    expect(widgets[:schreq][:by_school]).to eq([])
    expect(widgets[:coll][:by_school].pluck(:name)).to eq([ "Alpha School", "Beta School" ])
  end

  it "shows no by_school lines with one school, no money without finance, and only the schools the person may open" do
    a, = build_schools
    mine = create(:user, company:, permissions: %w[dash plans], all_schools: false)
    UserSchool.create!(user: mine, school: a)
    sign_in_as(mine)
    get api_v1_dashboard_path, params: { widgets: %w[schs schreq] }

    expect(widgets[:schs]).to include(riders: 3, schools: 1)
    expect(widgets[:schs][:by_school].sole).to include(owed: nil)
    expect(widgets[:schreq]).not_to have_key(:by_school)
  end

  it "has no schs card for a company with no school" do
    sign_in_as(admin)
    get api_v1_dashboard_path
    expect(widgets).not_to have_key(:schs)
  end
end
