require "rails_helper"

# V9-R3: a route change told to the Convoy App (riders of a Corporate Shuttle), Tell Now / Change Time from the trip.
RSpec.describe "Route changes" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let!(:f) do
    within_tenant(company) do
      client = create(:client, name: "Google Asia Pacific", live_domains: %w[google.com])
      bus = create(:vehicle, plate: "PC8841T")
      bus.driver_schedules.create!(driver: create(:driver, name: "Daniel Wong"), starts_on: Date.new(2026, 1, 1))
      admin = create(:user, :admin, company:, name: "Marcus Lim")
      trip = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "corporate_shuttle", client_id: client.id, title: "MBC Campus Shuttle", route_label: "F", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
        vehicles_count: 1, price_by: "all", price_basis: "trip", trip_value: 1, notes: "Old note",
        stops_attributes: [ { position: 0, name: "Labrador Park MRT", use: "pu" }, { position: 1, name: "Alexandra Road", use: "both" }, { position: 2, name: "MBC", use: "do" } ],
        vehicle_requirements_attributes: [ { vehicle_type_id: create(:vehicle_type, seats: 23).id, count: 1 } ],
        runs_attributes: [ { direction: 1, position: 0, times: %w[07:30 07:40 07:55], slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] },
                           { direction: 1, position: 1, times: %w[08:30 08:40 08:55], slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] } ],
        price_table: [ { row: "all", col: "all", amount: 50 } ]
      }).trip
      { client:, admin:, trip:, late: trip.runs.last, alexandra: trip.stops.find { it.name == "Alexandra Road" } }
    end
  end

  before do
    travel_to Time.zone.local(2026, 11, 16, 12, 0) # Monday
    sign_in_as(f[:admin])
  end

  def rider(mobile: "9188 2045", email: "rachel@google.com", usual: true)
    account, token = app_user(mobile:)
    app_add_identity(token, kind: "email", value: email, tag: "work")
    link = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: account.id, company_id: company.id) }
    post "/api/v1/app/organisations/shuttle/#{link.id}/accept", headers: app_as(token), as: :json
    put "/api/v1/app/shuttles/#{link.id}/usual", params: { trip_id: f[:trip].id, run_id: f[:late].line_id, stop_id: f[:alexandra].line_id }, headers: app_as(token), as: :json if usual
    sign_in_as(f[:admin])
    [ account, link, token ]
  end

  def edit(from: "2026-11-25", tell: nil, **trip)
    patch api_v1_trip_path(f[:trip].id), params: { from:, tell:, trip: }.compact, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    json.dig(:meta, :route_change)
  end

  def moved = { runs_attributes: [ { id: f[:late].line_id, times: %w[08:45 08:55 09:10] } ] }
  def tell(id, **tell) = patch(tell_api_v1_route_change_path(id), params: { tell: }, as: :json)
  def alerts(account) = AppNotification.where(app_account_id: account.id, kind: "route_change")

  it "tells the riders of the route now, and the driver later: what changes, never the driver's notes" do
    rachel, link, = rider
    other, = rider(mobile: "9177 3301", email: "david@google.com", usual: false)
    change = edit(**moved, notes: "Park at the back")
    expect(change).to include(source: "trip_edit", from: "2026-11-25", one_day: false, show_until: "2026-12-02", by: { id: f[:admin].id, name: "Marcus Lim" })
    expect(change[:changes].map { it.values_at(:kind, :text, :was, :note).map { |t| t&.tr(" ", " ") } })
      .to eq([ [ "run", "8:45 AM run", "8:30 AM", "15 min later" ], [ "notes", "Notes", nil, "Changed" ] ])
    expect(change[:driver]).to include(state: "waiting", at: "2026-11-24T09:00:00.000+08:00", count: 0)
    expect(change[:others]).to include(who: "riders", state: "told", count: 1)

    alert = alerts(rachel).sole
    expect(alert).to have_attributes(target: "shuttle_route", target_id: link.id, trip_id: f[:trip].id)
    expect(alert.text("12").map { it.tr(" ", " ") }).to eq([ "MBC Campus Shuttle changes from Wed 25 Nov", "8:45 AM run (was 8:30 AM): 15 min later." ])
    expect(alert.text("24").last).to include("08:45 run (was 08:30)")
    expect(alerts(other)).to be_empty
  end

  it "tells riders only what is new when they knew an earlier edit the driver does not" do
    rachel, = rider
    edit(**moved)
    change = edit(runs_attributes: [ { direction: 1, position: 2, times: %w[09:30 09:40 09:55] } ])
    expect(change[:changes].pluck(:kind)).to eq(%w[run run_added])
    expect(alerts(rachel).order(:id).last.body.tr(" ", " ")).to eq("9:30 AM run: New.")
    # Put back: the riders were told, so they hear it; there is nothing left for the driver.
    back = edit(runs_attributes: [ { id: f[:late].line_id, times: %w[08:30 08:40 08:55] }, { id: within_tenant(company) { TripRunLine.maximum(:id) }, _destroy: true } ])
    expect(back[:driver][:state]).to eq("no_driver")
    expect(alerts(rachel).count).to eq(3)
  end

  it "takes the riders over when they still wait for an edit the driver knows, also past an edit with nothing to say" do
    rachel, = rider
    later = { driver_mode: "now", others_mode: "at", others_at: "2026-11-20T10:00:00+08:00" }
    first = edit(**moved, tell: later)[:id]
    edit(price: 60)
    second = edit(runs_attributes: [ { direction: 1, position: 2, times: %w[09:30 09:40 09:55] } ], tell: later)[:id]
    travel_to Time.zone.local(2026, 11, 20, 10, 0)
    RouteChangeTellJob.perform_now
    expect(second).not_to eq(first)
    expect(alerts(rachel).sole.body.lines.size).to eq(2)
  end

  it "does not tell riders about notes alone, or when Do Not Tell is picked" do
    rachel, = rider
    expect(edit(notes: "x")[:others]).to be_nil
    expect(edit(**moved, tell: { others_mode: "none" })[:others]).to include(state: "not_told")
    expect(alerts(rachel)).to be_empty
  end

  it "Tell Now and Change Time move the side that still waits" do
    rachel, = rider
    id = edit(**moved, tell: { others_mode: "at", others_at: "2026-11-20T10:00:00+08:00" })[:id]
    tell(id, driver_at: "2026-11-23T08:00:00+08:00")
    expect(json.dig(:data, :driver)).to include(state: "waiting", at: "2026-11-23T08:00:00.000+08:00")
    expect(json.dig(:data, :others)).to include(state: "waiting", at: "2026-11-20T10:00:00.000+08:00")

    tell(id, driver_mode: "now")
    expect(json.dig(:data, :driver)).to include(state: "told", count: 1, names: [ "Daniel Wong" ])
    expect(alerts(rachel)).to be_empty
    tell(id, driver_mode: "now")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :code)).to eq("not_waiting")

    tell(id, others_at: "2026-11-25T07:30:00+08:00")
    expect(error_fields.sole).to include(field: "tell.others_at", message: /after now and before the change/)
    tell(id, others_mode: "later")
    expect(error_fields.sole).to include(field: "tell.others_mode", code: "not_in_list")
    travel_to Time.zone.local(2026, 11, 20, 10, 0)
    RouteChangeTellJob.perform_now
    expect(alerts(rachel).count).to eq(1)
  end

  it "is read only for a Convoy Admin, and unknown to another company" do
    id = edit(**moved)[:id]
    admin = create(:user, :convoy_admin, company: nil)
    sign_in_as(admin)
    ActsAsTenant.without_tenant { AllowlistedJwt.where(user_id: admin.id).update_all(company_id: company.id) }
    tell(id, driver_mode: "now")
    expect(response).to have_http_status(:forbidden)
    sign_in_as(create(:user, :admin, company: create(:company)))
    tell(id, driver_mode: "now")
    expect(response).to have_http_status(:not_found)
  end
end

# V9-D2: the office is told when a driver has not seen a change: bell of whoever made it, Live Ops, School Live Ops, the dialog, Mark as Told
# (cases of logic/tests.js `chase`).
RSpec.describe "Route changes the driver has not seen" do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:marcus) { @marcus }

  before do
    travel_to at(6, 10) # Fri 6 Nov
    within_tenant(company) do
      @marcus = create(:user, :admin, company:, name: "Marcus Lim")
      @client = create(:client, name: "St. Stephen's School")
      @bus = create(:vehicle, plate: "PC8812K")
      @ahmad = create(:driver, name: "Ahmad bin Rahman", phone: "+6591234567")
      @bus.driver_schedules.create!(driver: @ahmad, starts_on: Date.new(2026, 1, 1))
      type = create(:vehicle_type)
      @am, @pm = [ [ "SSS AM", "06:45", "07:20" ], [ "SSS PM", "13:00", "14:00" ] ].map do |title, start_time, end_time|
        Trips::Save.call(trip: Trip.new, user: @marcus, attributes: {
          kind: "ad_hoc", client_id: @client.id, title:, starts_on: "2026-11-02", days: [ 0, 1, 2, 3, 4, 5, 6 ], end_mode: "never", start_time:, end_time:, price: 50,
          stops_attributes: [ { position: 0, name: "Blk 1", use: "pu" }, { position: 1, name: "SSS", use: "do" } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ], vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: @bus.id } ]
        }).trip
      end
    end
    @am_change = edit(@am, "06:40")
    @pm_change = edit(@pm, "12:55")
  end

  # Both from Mon 9 Nov, told at once.
  def edit(trip, start_time, from: "2026-11-09", tell: { driver_mode: "now" })
    within_tenant(company) { Trips::SaveFrom.call(trip: Trip.find(trip.id), attributes: { start_time: }, from: Date.parse(from), user: marcus, tell:).route_change }
  end

  def at(day, hour = 0, min = 0) = Time.zone.local(2026, 11, day, hour, min)
  def run_of(trip, day = 9) = within_tenant(company) { TripOccurrence.find_by!(trip_id: trip.id, date: Date.new(2026, 11, day)) }
  def late(now = nil) = within_tenant(company) { RouteChanges::NotSeen.call(RouteChange.all, now: now || Time.current).map(&:title) }
  def seen!(change) = within_tenant(company) { RouteChangeTrip.find_by!(route_change_id: change.id).update!(seen_at: Time.current) }

  def bell(user = marcus)
    sign_in_as(user)
    get "/api/v1/trip_notifications"
    json[:data].select { it[:kind] == "route_change_not_seen" }
  end

  it "are chased from 5 PM the day before until each trip starts" do
    expect([ at(8, 16, 59), at(8, 17), at(9, 6, 40), at(9, 12, 55) ].map { late(it) }).to eq([ [], [ "SSS AM", "SSS PM" ], [ "SSS PM" ], [] ])
    seen!(@am_change)
    expect(late(at(8, 18))).to eq([ "SSS PM" ])
    within_tenant(company) { RouteChanges::MarkTold.call(@pm_change, user: marcus) }
    expect(late(at(8, 18))).to eq([])
  end

  it "are chased at once when made after 5 PM for the next day, and once sent when the office picked a later time" do
    travel_to at(8, 19)
    edit(@am, "06:35", from: "2026-11-10")
    expect(late).to eq([ "SSS AM", "SSS PM" ]) # still Monday's
    travel_to at(9, 19)
    edit(@am, "06:30", from: "2026-11-10", tell: { driver_at: "2026-11-09T21:00:00+08:00" })
    expect(late).to eq([ "SSS AM" ]) # the edit of the evening before, sent then
    change = edit(@pm, "12:50", from: "2026-11-10", tell: { driver_at: "2026-11-09T21:00:00+08:00" })
    expect(late).to eq([ "SSS AM" ])
    travel_to at(9, 21)
    RouteChangeTellJob.perform_now
    expect(late).to eq([ "SSS AM", "SSS PM" ])
    expect(within_tenant(company) { RouteChanges::NotSeen.call(RouteChange.where(id: change.id)).sole.since }).to eq(at(9, 21))
  end

  it "are the new driver's to see when the run changes hands; gone when it is cancelled or started early" do
    seen!(@am_change)
    within_tenant(company) do
      spare = create(:vehicle, plate: "PD4472H")
      spare.driver_schedules.create!(driver: create(:driver, name: "Siti"), starts_on: Date.new(2026, 1, 1))
      Occurrences::Move.call(occurrence: run_of(@am), vehicle: spare, scope: "one", user: marcus)
    end
    expect(late(at(8, 18))).to eq([ "SSS AM", "SSS PM" ])
    travel_to at(9, 6)
    run_of(@am).update_columns(started_at: at(9, 5, 50))
    expect(late).to eq([ "SSS PM" ])
    within_tenant(company) { Occurrences::Edit.new(run_of(@pm), marcus).cancel! }
    expect(late).to eq([])
  end

  it "ring the bell of the person who made the change only" do
    travel_to at(8, 18)
    lines = bell
    expect(lines.pluck(:message)).to eq([ "SSS AM changes tomorrow", "SSS PM changes tomorrow" ]).or eq([ "SSS PM changes tomorrow", "SSS AM changes tomorrow" ])
    expect(lines.find { it[:route_change_id] == @pm_change.id }).to include(
      detail: "Ahmad bin Rahman has not seen the changes. Call the driver | St. Stephen's School", unseen: true, occurred_at: "2026-11-08T17:00:00.000+08:00", from: "2026-11-09",
      drivers: [ hash_including(name: "Ahmad bin Rahman", phone: "+6591234567") ], plate: "PC8812K"
    )
    expect(json.dig(:meta, :unseen_count)).to eq(2)
    patch "/api/v1/trip_notifications/seen"
    expect(bell.pluck(:unseen)).to eq([ false, false ])
    expect(bell(create(:user, :admin, company:))).to eq([])
  end

  it "are at the top of Needs Attention in the client's Live Ops view, and of the school's Live Ops" do
    travel_to at(8, 18)
    view, other, school = within_tenant(company) do
      [ LiveView.create!(client: @client, share: "all"), LiveView.create!(client: create(:client, name: "Google"), share: "all"),
        School.create!(name: "St. Stephen's School", short_name: "SSS", client: @client, lat: 1.3, lng: 103.9) ]
    end
    sign_in_as(marcus)
    get board_api_v1_live_view_path(view.id)
    expect(json.dig(:data, :attention, 0)).to include(title: "SSS AM changes tomorrow", start_time_hm: "06:40",
                                                      attention: [ hash_including(code: "route_change_not_seen", message: "Ahmad bin Rahman has not seen the changes", route_change_id: @am_change.id) ])
    expect(json.dig(:data, :kpis, :needs_attention)).to eq(json.dig(:data, :attention).size)
    get board_api_v1_live_view_path(other.id)
    expect(json.dig(:data, :attention)).to eq([])

    get "/api/v1/schools/#{school.id}/live"
    expect(json.dig(:data, :route_changes).map { it.slice(:route_change_id, :title, :from) })
      .to eq([ { route_change_id: @am_change.id, title: "SSS AM changes tomorrow", from: "2026-11-09" }, { route_change_id: @pm_change.id, title: "SSS PM changes tomorrow", from: "2026-11-09" } ])
  end

  it "open Route Changes: what changes, seen or not, the driver's number, Mark as Told with who and when" do
    travel_to at(8, 18)
    sign_in_as(marcus)
    get api_v1_route_change_path(@pm_change.id)
    run = run_of(@pm)
    expect(json[:data]).to include(title: "SSS PM", from: "2026-11-09", client: { id: @client.id, name: "St. Stephen's School" }, by: { id: marcus.id, name: "Marcus Lim" }, summary: "New times", late: 1)
    expect(json.dig(:data, :trips)).to eq([ {
      trip_id: run.id, date: "2026-11-09", start_time: "12:55", trip_label: run.trip_label, driver: { kind: "own", id: @ahmad.id, name: "Ahmad bin Rahman", phone: "+6591234567" }, plate: "PC8812K",
      state: "not_seen", seen_at: nil, told_at: nil, told_by: nil, late: true, can_tell: true
    } ])

    post told_api_v1_route_change_path(@pm_change.id), params: { trip_id: run.id }, as: :json
    expect(json.dig(:data, :trips, 0)).to include(state: "told", told_at: "2026-11-08T18:00:00.000+08:00", told_by: { id: marcus.id, name: "Marcus Lim" }, late: false, can_tell: false)
    travel_to at(8, 19)
    post told_api_v1_route_change_path(@pm_change.id), as: :json # again: the first one stays
    expect(json.dig(:data, :trips, 0, :told_at)).to eq("2026-11-08T18:00:00.000+08:00")
    seen!(@pm_change)
    get api_v1_route_change_path(@pm_change.id)
    expect(json.dig(:data, :trips, 0, :state)).to eq("seen")

    post told_api_v1_route_change_path(@am_change.id), params: { trip_id: run.id }, as: :json
    expect(response).to have_http_status(:not_found)
  end

  it "cannot be marked before the driver was sent them; read only for a Convoy Admin; unknown to another company" do
    waiting = edit(@am, "06:30", from: "2026-11-20", tell: { driver_at: "2026-11-19T09:00:00+08:00" })
    sign_in_as(marcus)
    get api_v1_route_change_path(waiting.id)
    expect(json.dig(:data, :trips, 0)).to include(state: "waiting", late: false, can_tell: false)
    post told_api_v1_route_change_path(waiting.id), as: :json
    expect(json.dig(:error, :code)).to eq("not_sent")

    admin = create(:user, :convoy_admin, company: nil)
    sign_in_as(admin)
    ActsAsTenant.without_tenant { AllowlistedJwt.where(user_id: admin.id).update_all(company_id: company.id) }
    get api_v1_route_change_path(@am_change.id)
    expect(json.dig(:data, :trips, 0, :can_tell)).to be(false)
    post told_api_v1_route_change_path(@am_change.id), as: :json
    expect(response).to have_http_status(:forbidden)

    sign_in_as(create(:user, :admin, company: create(:company)))
    get api_v1_route_change_path(@am_change.id)
    expect(response).to have_http_status(:not_found)
  end
end

RSpec.describe "Route changes of a School Bus route" do
  include_context "convoy app child mode"

  def push = within_tenant(company) { RouteChanges::Tell.call(ids: RouteChange.pluck(:id)) }

  def change(route, **more)
    within_tenant(company) do
      base = RouteChanges::Shape.of_route(route, day)
      yield
      RouteChanges::Record.call(source: "plan", school_route: route.reload, base:, from: day + 2, user: create(:user, :admin, company:), **more)
    end
  end

  it "tells each Family about their own child, once per account, and counts the rest" do
    record = change(f[:route]) { f[:stops][2].update!(scheduled_time: "07:15") }
    expect(record).to have_attributes(others: "parents", families: 1, tell_driver_at: nil)
    push
    expect(AppNotification.where(kind: "route_change").pluck(:app_account_id)).to match_array([ rachel, david, grandma ].map { it.first.id })
    alert = AppNotification.where(kind: "route_change").first
    expect(alert.text("12").map { it.tr(" ", " ") }).to eq([ "Ethan's bus changes from Thu 5 Nov", "From Thu 5 Nov, Ethan is picked up at 7:15 AM (was 7:20 AM) at Blk 412 Bedok North." ])
    push
    expect(AppNotification.where(kind: "route_change").count).to eq(3)
  end

  it "says nothing to a Family whose child keeps the same stop and time" do
    record = change(f[:route]) { f[:stops][0].update!(scheduled_time: "06:55") } # Kara's stop; not in the app
    expect(record.families).to eq(1)
    push
    expect(AppNotification.where(kind: "route_change")).to be_empty
    expect(record.reload).to have_attributes(others_told: 0, others_sent_at: be_present)
  end
end
