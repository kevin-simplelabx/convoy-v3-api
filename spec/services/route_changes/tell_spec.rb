require "rails_helper"

# V9-R3: a saved route change, who is told when (Q6, Q11), one message per person, and no early or double word from
# DriverApp::RunNotifications.
RSpec.describe RouteChanges do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }
  let(:bus) { create(:vehicle, plate: "PC1111A") }
  let(:driver) { create(:driver, name: "Ahmad") }

  # Wed 3 Feb 2027, noon.
  before { travel_to Time.zone.local(2027, 2, 3, 12, 0) }

  around { |example| ActsAsTenant.with_tenant(company) { example.run } }

  def feb(day, hour = 0, min = 0) = Time.zone.local(2027, 2, day, hour, min)

  def trip(**attrs)
    bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 1, 1)) if bus.driver_schedules.none?
    Trips::Save.call(trip: Trip.new, user:, attributes: {
      kind: "ad_hoc", client: create(:client), title: "Office Bus", starts_on: Date.new(2027, 1, 4), days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
      start_time: "07:15", end_time: "08:00", price: 50, stops_attributes: [ { position: 0, name: "Bishan", use: "pu" }, { position: 1, name: "MBC", use: "do" } ],
      vehicle_requirements_attributes: [ { vehicle_type_id: (VehicleType.find_by(key: "van") || create(:vehicle_type, key: "van")).id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
    }.merge(attrs)).trip.tap { DriverNotification.delete_all }
  end

  def edit(trip, tell: {}, from: nil, one_day: false, **attributes)
    Trips::SaveFrom.call(trip: Trip.find(trip.id), attributes:, from: from && Date.new(2027, 2, from), one_day:, user:, tell:).route_change&.then { RouteChange.find_by(id: it.id) }
  end

  def bell = DriverNotification.order(:id).map { [ it.kind, it.title, it.body ].map { |t| t.tr("\u00a0", " ") } }
  def lines(change) = RouteChangeText.lines(change.items.reload, "24").map { it.values_at(:text, :was).compact.join(" was ") }
  def job = RouteChangeTellJob.perform_now

  describe "when the driver is told" do
    it "is the last working day before at 9:00 AM, past the weekend and a public holiday" do
      create(:public_holiday, company:, date: Date.new(2027, 2, 12), name: "Bank day") # a Friday
      expect(edit(trip, from: 15, start_time: "07:00")).to have_attributes(from_on: Date.new(2027, 2, 15), tell_driver_at: feb(11, 9), driver_sent_at: nil)
    end

    it "is now when that has passed, and the driver hears it once" do
      change = edit(trip, from: 4, start_time: "07:00")
      expect(change).to have_attributes(driver_sent_at: Time.current, drivers_told: 1)
      expect(bell).to eq([ [ "route.changed", "Office Bus changes from Thu 4 Feb", "Start 7:00 AM (was 7:15 AM)." ] ])
      expect(change.trips.sole).to have_attributes(driver_id: driver.id, occurrence_date: Date.new(2027, 2, 4), seen_at: nil)
    end

    it "is the time picked: not a word before it, then one message from the job" do
      change = edit(trip, from: 4, start_time: "07:00", tell: { driver_mode: "at", driver_at: "2027-02-03T18:00:00+08:00" })
      expect([ change.driver_sent_at, bell, job ]).to eq([ nil, [], 0 ])
      travel_to feb(3, 18)
      expect([ job, job ]).to eq([ 1, 0 ])
      expect(bell.size).to eq(1)
    end

    it "is before the change and after now" do
      [ "2027-02-03T11:59:00+08:00", "2027-02-04T07:00:00+08:00", "soon" ].each do |driver_at|
        expect { edit(trip, from: 4, start_time: "07:00", tell: { driver_at: }) }.to raise_error(ApplicationService::Error) { |e| expect(e.fields.sole[:field].to_s).to eq("tell.driver_at") }
      end
      expect(RouteChange.count).to eq(0)
    end

    it "is before the old date when a one-off trip moves to a later one; its old and new run say nothing by themselves" do
      once = trip(days: [], end_mode: "none", starts_on: Date.new(2027, 2, 4))
      expect { edit(once, starts_on: "2027-02-10", tell: { driver_at: "2027-02-09T09:00:00+08:00" }) }.to raise_error(ApplicationService::Error, /before the change/)
      change = edit(once, starts_on: "2027-02-05", tell: { driver_at: "2027-02-03T15:00:00+08:00" })
      expect([ lines(change), bell ]).to eq([ [ "Fri 5 Feb was Thu 4 Feb" ], [] ])
      travel_to feb(3, 15)
      job
      expect(bell).to eq([ [ "route.changed", "Office Bus changes from Fri 5 Feb", "Fri 5 Feb (was Thu 4 Feb)." ] ])
    end

    it "has nobody to tell without a driver" do
      bus.driver_schedules.create!(driver:, starts_on: Date.new(2026, 1, 1))
      none = trip(vehicle_slots_attributes: [])
      expect(edit(none, from: 10, start_time: "07:00")).to have_attributes(tell_driver_at: nil, driver_sent_at: nil)
    end

    it "is at once for a run on the road, whatever was picked" do
      running = trip(start_time: "11:50", end_time: "13:00")
      change = edit(running, from: 3, notes: "Gate B", tell: { driver_at: "2027-02-03T12:30:00+08:00" })
      expect(change).to have_attributes(from_on: Date.new(2027, 2, 3), driver_sent_at: Time.current)
      expect(bell).to eq([ [ "route.changed", "Office Bus changes from Wed 3 Feb", "Notes." ] ])
    end

    it "writes nothing for a trip that has run, or a price alone" do
      done = trip(days: [], end_mode: "none", starts_on: Date.new(2027, 2, 1))
      expect(edit(done, start_time: "07:00")).to be_nil
      expect(edit(trip, from: 10, price: 60)).to be_nil
      expect(RouteChange.count).to eq(0)
    end
  end

  describe "edits before anyone was told" do
    it "go out as one change with the net difference" do
      office = trip
      first = edit(office, from: 10, start_time: "07:00")
      second = edit(office, from: 10, start_time: "07:05", notes: "Gate B")
      expect(second.id).to eq(first.id)
      expect(lines(second)).to eq([ "Start 07:05 was 07:15", "Notes" ])
      expect(second.tell_driver_at).to eq(first.tell_driver_at)
      travel_to feb(9, 9)
      job
      expect(bell).to eq([ [ "route.changed", "Office Bus changes from Wed 10 Feb", "Start 7:05 AM (was 7:15 AM). Notes." ] ])
    end

    it "are gone when the trip is put back" do
      office = trip
      edit(office, from: 10, start_time: "07:00")
      expect(edit(office, from: 10, start_time: "07:15")).to be_nil
      expect(RouteChange.count).to eq(0)
    end

    it "stay apart for another date, for one day, and once the driver has been told" do
      office = trip
      edit(office, from: 10, start_time: "07:00")
      edit(office, from: 17, start_time: "07:20")
      edit(office, from: 10, one_day: true, start_time: "06:50")
      expect(RouteChange.count).to eq(3)
      told = edit(office, from: 17, start_time: "07:20", notes: "Gate C", tell: { driver_mode: "now" })
      expect(lines(told)).to eq([ "Start 07:20 was 07:00", "Notes" ])
      again = edit(office, from: 17, notes: nil)
      expect(again.id).not_to eq(told.id)
      expect(lines(again)).to eq([ "Notes" ])
    end

    it "merge for a one-off trip whatever the date it moves to" do
      once = trip(days: [], end_mode: "none", starts_on: Date.new(2027, 2, 10))
      edit(once, starts_on: "2027-02-12")
      change = edit(once, starts_on: "2027-02-15")
      expect(RouteChange.count).to eq(1)
      expect([ change.from_on, lines(change), change.tell_driver_at ]).to eq([ Date.new(2027, 2, 15), [ "Mon 15 Feb was Wed 10 Feb" ], feb(9, 9) ])
      expect(edit(once, starts_on: "2027-02-10")).to be_nil
      expect(RouteChange.count).to eq(0)
    end
  end

  describe "DriverApp::RunNotifications" do
    it "still tells a new time, a new bus and a new driver that no route change carries" do
      office = trip
      Trips::SaveFrom.call(trip: office, attributes: { start_time: "07:00" }, from: Date.new(2027, 2, 4), user:) # a dry run's times: no route change
      expect(bell.map(&:first)).to eq([ "run_changed" ])
      DriverNotification.delete_all
      other = create(:vehicle, plate: "PD2222B")
      other.driver_schedules.create!(driver: create(:driver, name: "Bala"), starts_on: Date.new(2026, 1, 1))
      edit(office, from: 4, start_time: "06:50", tell: { driver_at: "2027-02-03T18:00:00+08:00" },
                   vehicle_slots_attributes: [ { id: Trip.find(office.id).on(Date.new(2027, 2, 4)).vehicle_slots.sole.id, slot_no: 1, vehicle_id: other.id } ])
      expect(DriverNotification.pluck(:driver_id, :kind)).to contain_exactly([ Driver.find_by!(name: "Bala").id, "run_assigned" ], [ driver.id, "run_unassigned" ])
    end

    it "says at once that tomorrow's run is off when the days change later in the week" do
      edit(trip, from: 4, days: [ 1, 3 ]) # Thu 4 Feb no longer runs; the next run is Mon 8
      expect(bell.map(&:first)).to include("run_removed")
      expect(RouteChange.sole).to have_attributes(from_on: Date.new(2027, 2, 8), tell_driver_at: feb(5, 9))
    end
  end

  describe "Every Run From and Import Route List" do
    def every_run_from(trip, day, start)
      Occurrences::Edit.new(TripOccurrence.find_by!(trip_id: trip.id, date: Date.new(2027, 2, day)), user).change_from_here!(start)
    end

    it "keeps the new time as a route change, told once at the default time; an Undo takes it away" do
      office = trip
      every_run_from(office, 10, "07:00")
      expect(RouteChange.sole).to have_attributes(source: "trip_edit", from_on: Date.new(2027, 2, 10), one_day: false, tell_driver_at: feb(9, 9), created_by: user)
      expect(lines(RouteChange.sole)).to eq([ "Start 07:00 was 07:15" ])
      every_run_from(office, 10, "07:15")
      expect([ RouteChange.count, DriverNotification.count ]).to eq([ 0, 0 ])
    end

    it "tells tomorrow's driver at once, in one line" do
      every_run_from(trip, 4, "07:00")
      expect(bell.map(&:first)).to eq([ "route.changed" ])
      expect(RouteChange.sole.driver_sent_at).to eq(Time.current)
    end

    it "keeps the students and stops of a new route list as a route change" do
      school = trip(kind: "school_run", direction: "to_school", stops_attributes: [
        { position: 0, name: "Blk 1", scheduled_time: "07:15", students_attributes: [ { position: 0, name: "Ann", phone: "91234567" }, { position: 1, name: "Ben", phone: "92345678" } ] },
        { position: 1, name: "School", scheduled_time: "07:50" }
      ])
      list = { trip_attributes: { stops_attributes: [
        { position: 0, name: "Blk 1", scheduled_time: "07:15", students_attributes: [ { position: 0, name: "Ann", phone: "91234567" }, { position: 1, name: "Cai", phone: "93456789" } ] },
        { position: 1, name: "School", scheduled_time: "07:50", students_attributes: [] }
      ] } }
      SchoolRuns::ApplyRouteList.call(trip: Trip.includes(*Trip::FULL_INCLUDES).find(school.id), review: list, apply_from: Date.new(2027, 2, 10), user:, file_name: "route.csv")
      change = RouteChange.sole
      expect(change).to have_attributes(from_on: Date.new(2027, 2, 10), tell_driver_at: feb(9, 9), driver_sent_at: nil, others: "parents", families: 1)
      expect(change.items.pluck(:kind)).to contain_exactly("joins", "leaves")
    end
  end

  describe "the evening before" do
    let!(:change) { edit(trip, from: 11, start_time: "07:00", tell: { driver_mode: "now" }) } # Thursday

    before { DriverNotification.delete_all }

    it "reminds a driver who has not seen it, once, from 5 PM" do
      travel_to feb(10, 16, 59)
      expect(job).to eq(0)
      travel_to feb(10, 17)
      expect([ job, job ]).to eq([ 1, 0 ])
      expect(bell).to eq([ [ "route.changed", "Changes start tomorrow", "Office Bus from Thu 11 Feb: Start 7:00 AM (was 7:15 AM)." ] ])
    end

    it "leaves alone a driver who tapped Got It or was called" do
      change.trips.sole.update!(seen_at: Time.current)
      travel_to feb(10, 17)
      job
      expect(bell).to be_empty
    end

    it "tells the driver who has the run now" do
      other = create(:vehicle, plate: "PD2222B")
      bala = create(:driver, name: "Bala")
      other.driver_schedules.create!(driver: bala, starts_on: Date.new(2026, 1, 1))
      Occurrences::Move.call(occurrence: TripOccurrence.find_by!(trip_id: change.trip_id, date: Date.new(2027, 2, 11)), vehicle: other, scope: "one", user:)
      travel_to feb(10, 17)
      job
      expect(DriverNotification.where(kind: "route.changed").pluck(:driver_id)).to eq([ bala.id ])
      expect(change.trips.reload.map(&:driver_id)).to eq([ driver.id, bala.id ])
    end
  end

  it "says what the trip is when it is sent, and drops a change whose trip is deleted" do
    office = trip
    change = edit(office, from: 10, start_time: "07:00")
    Trips::SaveFrom.call(trip: Trip.find(office.id), attributes: { start_time: "06:45" }, from: Date.new(2027, 2, 10), user:)
    travel_to feb(9, 9)
    job
    expect(lines(change)).to eq([ "Start 06:45 was 07:15" ])

    later = edit(office, from: 22, start_time: "07:00")
    Trip.find(office.id).discard!
    travel_to feb(19, 9)
    job
    expect(RouteChange.exists?(later.id)).to be(false)
  end

  it "drops a change that starts after the trip's new end" do
    office = trip
    change = edit(office, from: 22, start_time: "07:00")
    edit(office, end_mode: "date", ends_on: "2027-02-15")
    travel_to feb(19, 9)
    job
    expect(RouteChange.exists?(change.id)).to be(false)
  end

  it "goes in one message when two trips of a driver change at the same time" do
    2.times { |i| edit(trip(title: "Bus #{i + 1}", start_time: "#{12 + i}:15", end_time: "#{12 + i}:45"), from: 10, notes: "x") }
    travel_to feb(9, 9)
    job
    expect(bell).to eq([ [ "route.changed", "2 route changes", "Bus 1 from Wed 10 Feb: Notes.\nBus 2 from Wed 10 Feb: Notes." ] ])
  end

  describe "parents of a School Run" do
    let(:run) do
      trip(kind: "school_run", direction: "to_school", stops_attributes: [
        { position: 0, name: "Blk 1", scheduled_time: "07:15", students_attributes: [ { name: "Ann", phone: "91234567" }, { name: "Ben", phone: "9123 4567" } ] },
        { position: 1, name: "Blk 2", scheduled_time: "07:25", students_attributes: [ { name: "Cai", phone: "92345678" } ] }, { position: 2, name: "School", scheduled_time: "07:50" }
      ])
    end

    it "are counted, one per family; nobody is messaged (no Convoy App link), and their numbers are not copied" do
      first = Trip.find(run.id).stops.first
      change = edit(run, from: 10, stops_attributes: [ { id: first.line_id, scheduled_time: "07:10" } ])
      expect(change).to have_attributes(others: "parents", families: 1, others_mode: "now", others_sent_at: Time.current, others_told: 0)
      expect(change.base.to_json).not_to match(/1234567|2345678/)
      expect(RouteChangeBlueprint.render_as_hash(change)[:others]).to include(state: "recorded", families: 1)
    end

    it "clears them with the student data after 7 years" do
      edit(run, from: 10, notes: "x")
      Trip.find(run.id).update!(end_mode: "date", ends_on: Date.new(2027, 3, 1))
      travel_to Time.zone.local(2034, 4, 1)
      SchoolRuns::Purge.call
      expect(RouteChange.count + RouteChangeItem.count).to eq(0)
    end
  end
end
