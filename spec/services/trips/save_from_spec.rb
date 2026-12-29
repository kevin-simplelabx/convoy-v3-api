require "rails_helper"

# V9-R2: an edit from a date on, or for one date (prototype logic/tests.js "edit trip" split cases).
RSpec.describe Trips::SaveFrom do
  let(:company) { create(:company) }
  let(:user) { create(:user, :admin, company:) }
  let(:bus) { create(:vehicle, plate: "PC1111A") }
  let(:other_bus) { create(:vehicle, plate: "PC2222B") }

  # Mon 1 Feb 2027 is the trip's first day; the office edits on Sun 31 Jan.
  before { travel_to Time.zone.local(2027, 1, 31, 12, 0) }

  around { |example| ActsAsTenant.with_tenant(company) { example.run } }

  def stop(name, position, time = nil, **attrs) = { position:, name:, use: position.zero? ? "pu" : "do", scheduled_time: time, **attrs }

  def series(**attrs)
    described = { kind: "ad_hoc", client: create(:client), title: "Office Bus", starts_on: Date.new(2027, 2, 1), days: [ 1, 2, 3, 4, 5 ], end_mode: "date",
                  ends_on: Date.new(2027, 3, 31), start_time: "07:15", end_time: "08:00", price: 2000, price_basis: "month", skip_public_holidays: false,
                  stops_attributes: [ stop("Bishan", 0, "07:15"), stop("Novena", 1, "07:30"), stop("MBC", 2, "08:00") ], stop_times_set: true,
                  vehicle_requirements_attributes: [ { vehicle_type_id: vehicle_type("van").id, count: 1 } ],
                  vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] }
    Trips::Save.call(trip: Trip.new, attributes: described.merge(attrs), user:).trip
  end

  def vehicle_type(key) = VehicleType.find_by(key:) || create(:vehicle_type, key:)
  def feb(day) = Date.new(2027, 2, day)
  def run(trip, date, **where) = TripOccurrence.find_by!(trip_id: trip.id, date:, part: 1, **where)
  def times(trip, *days) = days.map { run(trip, feb(it)).start_time_hm }
  def save(trip, from:, one_day: false, **attributes) = described_class.call(trip: Trip.find(trip.id), attributes:, from:, one_day:, user:)
  def points(trip, day) = Occurrences::Stops.planned(run(trip, feb(day))).map { [ it[:name], it[:planned_time] ] }
  def stops_of(trip, date = feb(1)) = Trip.find(trip.id).on(date).stops.to_a
  def expect_all_well = expect([ Occurrences::Verify.call, TripRevisions::Check.call ]).to eq([ [], [] ])

  describe "From Date" do
    it "ends the old times the day before; the bus of the day and cancelled dates stay" do
      trip = series
      Occurrences::Move.call(occurrence: run(trip, feb(3)), vehicle: other_bus, scope: "one", user:)
      Occurrences::Move.call(occurrence: run(trip, feb(11)), vehicle: other_bus, scope: "one", user:)
      Occurrences::Edit.new(run(trip, feb(12)), user).cancel!
      number = run(trip, feb(10)).trip_label

      result = save(trip, from: feb(10), start_time: "07:10", stops_attributes: [ { id: stops_of(trip).first.line_id, scheduled_time: "07:10" } ])

      expect(result).to have_attributes(split: true, from: feb(10), until: Date.new(2027, 3, 31), one_day: false)
      expect(times(trip, 1, 9, 10, 11)).to eq(%w[07:15 07:15 07:10 07:10])
      expect([ 3, 10, 11 ].map { run(trip, feb(it)).vehicle.plate }).to eq(%w[PC2222B PC1111A PC2222B])
      expect(run(trip, feb(12))).to be_cancelled
      expect(run(trip, feb(10)).trip_label).to eq(number)
      expect(points(trip, 9).first).to eq([ "Bishan", "07:15" ])
      expect(points(trip, 10)).to eq([ [ "Bishan", "07:10" ], [ "Novena", "07:30" ], [ "MBC", "08:00" ] ])
      expect_all_well
    end

    it "changes the whole trip from its first day, without a second revision" do
      trip = series
      result = save(trip, from: feb(1), start_time: "07:00", stops_attributes: [ { id: stops_of(trip).first.line_id, scheduled_time: "07:00" } ])
      expect(result.split).to be(false)
      expect(TripRevision.where(trip_id: trip.id).pluck(:valid_from, :start_time)).to eq([ [ feb(1), 420 ] ])
      expect(times(trip, 1, 10)).to eq(%w[07:00 07:00])
    end

    it "keeps a stop's id over the change, adds and takes off stops, and never changes the runs before" do
      trip = series
      bishan, novena, mbc = stops_of(trip)
      save(trip, from: feb(10), stops_attributes: [ { id: novena.line_id, _destroy: true }, { id: mbc.line_id, position: 1 }, stop("Harbourfront", 2, "08:10") ])

      expect(points(trip, 9).map(&:first)).to eq(%w[Bishan Novena MBC])
      expect(points(trip, 10).map(&:first)).to eq(%w[Bishan MBC Harbourfront])
      expect(stops_of(trip, feb(10)).map(&:line_id).first(2)).to eq([ bishan.line_id, mbc.line_id ])
      expect(stops_of(trip, feb(9)).map(&:line_id)).to eq([ bishan, novena, mbc ].map(&:line_id))
    end

    it "charges a monthly price once in the month the trip changes" do
      trip = series
      month = -> { TripOccurrence.where(trip_id: trip.id, date: feb(1)..feb(28)).sum(:price).round }
      expect(month.call).to eq(2000)
      save(trip, from: feb(10), start_time: "07:10", stops_attributes: [ { id: stops_of(trip).first.line_id, scheduled_time: "07:10" } ])
      expect(month.call).to eq(2000)
      save(trip, from: feb(17), one_day: true, notes: "Gate B")
      expect(month.call).to eq(2000)
      entity = travel_to(Time.zone.local(2027, 3, 2)) do
        TripOccurrence.where(trip_id: trip.id, date: feb(1)..feb(28)).update_all(status: "completed", completed_via: "driver", ended_at: Time.current)
        ClientInvoices::Billable.call(month: feb(1)).first
      end
      expect(entity.bill.sum(&:price).round).to eq(2000)
    end

    it "starts a new price with a new route, and the runs before keep theirs" do
      trip = series(price: 100, price_basis: "trip")
      save(trip, from: feb(10), price: 120, notes: "New gate")
      expect([ 9, 10 ].map { run(trip, feb(it)).price }).to eq([ 100, 120 ])
      expect([ 9, 10 ].map { run(trip, feb(it)).trip.price }).to eq([ 100, 120 ])
    end

    it "changes every date still to run when only the price, the vehicles or a pin changes" do
      trip = series(price: 100, price_basis: "trip")
      save(trip, from: feb(10), notes: "New gate")
      expect(save(trip, from: feb(5), price: 130, stops_attributes: [ { id: stops_of(trip).last.line_id, address: "10 Pasir Panjang Rd" } ]).split).to be(false)

      expect(TripRevision.where(trip_id: trip.id).order(:valid_from).pluck(:valid_from, :price, :notes)).to eq([ [ feb(1), 130, nil ], [ feb(10), 130, "New gate" ] ])
      expect([ 1, 9, 10 ].map { run(trip, feb(it)).price }).to eq([ 130, 130, 130 ])
      expect([ feb(1), feb(10) ].map { stops_of(trip, it).last.address }).to eq([ "10 Pasir Panjang Rd" ] * 2)
      expect_all_well
    end

    it "changes the trip itself for an office field, without a version" do
      trip = series
      save(trip, from: feb(10), notes: "Second")
      allow(TripRevisions::Copy).to receive(:call).and_call_original
      save(trip, from: feb(5), requestor_name: "Priya", end_mode: "date", ends_on: feb(26))
      expect(TripRevisions::Copy).not_to have_received(:call)
      expect([ feb(1), feb(10) ].map { run(trip, it).trip.requestor_name }).to eq(%w[Priya Priya])
      expect(TripOccurrence.where(trip_id: trip.id).maximum(:date)).to eq(feb(26))
      expect_all_well
    end

    it "stops at a later change already saved" do
      trip = series
      save(trip, from: feb(10), notes: "Second")
      expect(save(trip, from: feb(3), notes: "First").until).to eq(feb(9))
      expect([ 2, 3, 9, 10 ].map { run(trip, feb(it)).trip.notes }).to eq([ nil, "First", "First", "Second" ])
    end

    it "leaves no trace when the edit is put back" do
      trip = series
      save(trip, from: feb(10), notes: "Second")
      save(trip, from: feb(10), notes: nil)
      expect(TripRevision.where(trip_id: trip.id).count).to eq(1)
      expect(TripOccurrence.where(trip_id: trip.id).distinct.pluck(:trip_revision_id)).to eq(TripRevision.where(trip_id: trip.id).pluck(:id))
      expect_all_well
    end

    it "ends a series of N times on a date, counting the times before the change" do
      trip = series(end_mode: "count", occurrence_count: 10, ends_on: nil) # Mon to Fri: 1 to 12 Feb
      save(trip, from: feb(8), days: [ 1 ]) # 5 done, 5 Mondays left
      expect(Trip.find(trip.id)).to have_attributes(end_mode: "date", ends_on: Date.new(2027, 3, 8))
      expect(TripOccurrence.visible.where(trip_id: trip.id).order(:date).pluck(:date)).to eq([ 1, 2, 3, 4, 5, 8, 15, 22 ].map { feb(it) } + [ Date.new(2027, 3, 1), Date.new(2027, 3, 8) ])
      expect_all_well
    end

    it "drops This Date Only times when the start changes, and keeps them when it does not" do
      trip = series
      Occurrences::Edit.new(run(trip, feb(11)), user).shift_today!("07:30")
      save(trip, from: feb(10), notes: "New gate")
      expect(times(trip, 11)).to eq(%w[07:30])
      save(trip, from: feb(10), start_time: "07:10", stops_attributes: [ { id: stops_of(trip).first.line_id, scheduled_time: "07:10" } ])
      expect(run(trip, feb(11))).to have_attributes(start_time_hm: "07:10", shift_minutes: 0)
    end

    it "keeps a bus set From This Date On, also when it was set on the first day" do
      trip = series
      save(trip, from: feb(10), notes: "New gate")
      Occurrences::Move.call(occurrence: run(trip, feb(1)), vehicle: other_bus, scope: "later", user:)
      expect([ 1, 9, 10, 26 ].map { run(trip, feb(it)).vehicle.plate }.uniq).to eq(%w[PC2222B])
    end

    it "refuses a date that has passed or is after the last run" do
      trip = series
      expect { save(trip, from: Date.new(2027, 1, 30), notes: "x") }.to raise_error(ApplicationService::Error, /has passed/)
      expect { save(trip, from: Date.new(2027, 4, 1), notes: "x") }.to raise_error(ApplicationService::Error, /The trip ends on/)
    end

    it "takes the ids of a form opened on another version" do
      trip = series(kind: "school_run", direction: "to_school", stop_times_set: false, price_basis: "trip",
                    stops_attributes: [ stop("Blk 1", 0, "07:15", students_attributes: [ { position: 0, name: "Ann" }, { position: 1, name: "Ben" } ]), stop("School", 1, "08:00") ])
      save(trip, from: feb(10), notes: "New gate")
      first = stops_of(trip).first
      ann, ben = first.students.to_a
      save(trip, from: feb(10), stops_attributes: [ { id: first.line_id, students_attributes: [ { id: ann.id, name: "Ann Tan" }, { id: ben.id, _destroy: true } ] } ])
      expect(stops_of(trip, feb(9)).first.students.map(&:name)).to eq(%w[Ann Ben])
      expect(stops_of(trip, feb(10)).first.students.map { [ it.name, it.key ] }).to eq([ [ "Ann Tan", ann.key ] ])
    end
  end

  describe "today" do
    let(:trip) { series }

    before { trip && travel_to(Time.zone.local(2027, 2, 3, 7, 40)) } # Wed: the 07:15 run is on the road

    def start_run!(arrived:)
      today = run(trip, feb(3))
      today.update!(started_at: Time.zone.local(2027, 2, 3, 7, 5))
      arrived.each { |i| today.stop_events.create!(company_id: company.id, position: i, stop_name: "s#{i}", arrived_at: Time.current, source: "driver_app") }
      today
    end

    it "brings the new route to the run on the road; its time, bus and what was recorded stay" do
      today = start_run!(arrived: [ 0, 1 ])
      result = save(trip, from: feb(3), start_time: "07:10",
                          stops_attributes: [ { id: stops_of(trip).first.line_id, scheduled_time: "07:10" }, { id: stops_of(trip)[1].line_id, position: 2 },
                                              { id: stops_of(trip)[2].line_id, position: 3 }, stop("Toa Payoh", 1, "07:20") ])
      expect(result.moved_runs).to eq([ today.id ])
      today = TripOccurrence.find(today.id)
      expect(today).to have_attributes(start_time_hm: "07:15", vehicle: bus)
      expect(Occurrences::Stops.planned(today).pluck(:name)).to eq([ "Bishan", "Toa Payoh", "Novena", "MBC" ])
      expect(today.stop_events.pluck(:position, :stop_name)).to eq([ [ 0, "s0" ], [ 2, "s1" ] ])
      expect(times(trip, 2, 4)).to eq(%w[07:15 07:10])
      expect(points(trip, 2).map(&:first)).to eq(%w[Bishan Novena MBC])
      expect_all_well
    end

    it "keeps the time of a run its driver started early" do
      travel_to Time.zone.local(2027, 2, 3, 7, 0)
      today = start_run!(arrived: [])
      expect(save(trip, from: feb(3), start_time: "07:10", stops_attributes: [ { id: stops_of(trip).first.line_id, scheduled_time: "07:10" } ]).moved_runs).to eq([ today.id ])
      expect(times(trip, 3, 4)).to eq(%w[07:15 07:10])
      expect_all_well
    end

    it "keeps the old route on a run whose ticked stop is gone" do
      today = start_run!(arrived: [ 0, 1 ])
      result = save(trip, from: feb(3), stops_attributes: [ { id: stops_of(trip)[1].line_id, _destroy: true }, { id: stops_of(trip)[2].line_id, position: 1 } ])
      expect(result.kept_runs).to eq([ today.id ])
      expect(points(trip, 3).map(&:first)).to eq(%w[Bishan Novena MBC])
      expect(points(trip, 4).map(&:first)).to eq(%w[Bishan MBC])
    end

    it "can change again the same day after the first change has run" do
      TripOccurrence.where(trip_id: trip.id, date: ..feb(3)).update_all(ended_at: Time.current, status: "completed")
      travel_to Time.zone.local(2027, 2, 4, 6, 0)
      save(trip, from: feb(4), notes: "First")
      travel_to Time.zone.local(2027, 2, 4, 9, 0)
      TripOccurrence.where(trip_id: trip.id, date: feb(4)).update_all(started_at: Time.zone.local(2027, 2, 4, 7, 10), ended_at: Time.zone.local(2027, 2, 4, 8, 0), status: "completed")
      save(trip, from: feb(4), notes: "Second")
      expect([ 3, 4, 5 ].map { run(trip, feb(it)).trip.notes }).to eq([ nil, "First", "Second" ])
      expect(Trip.find(trip.id).notes).to eq("Second")
      expect_all_well
    end
  end

  describe "One Day" do
    it "changes that date only; the day after is as before" do
      trip = series
      extra = stops_of(trip)
      save(trip, from: feb(10), one_day: true, start_time: "07:00", days: [ 5, 4, 3, 2, 1 ],
                 stops_attributes: [ { id: extra[0].line_id, scheduled_time: "07:00" }, { id: extra[1].line_id, _destroy: true }, { id: extra[2].line_id, position: 1 } ])
      expect(times(trip, 9, 10, 11)).to eq(%w[07:15 07:00 07:15])
      expect([ 9, 10, 11 ].map { points(trip, it).size }).to eq([ 3, 2, 3 ])
      expect(Trip.find(trip.id)).to have_attributes(start_time_hm: "07:15", days: [ 1, 2, 3, 4, 5 ])
      expect_all_well
    end

    it "keeps its day through a later From Date change, and goes when it is put back" do
      trip = series
      save(trip, from: feb(10), one_day: true, notes: "Today only")
      save(trip, from: feb(8), notes: "New gate")
      expect([ 5, 8, 10, 11 ].map { run(trip, feb(it)).trip.notes }).to eq([ nil, "New gate", "Today only", "New gate" ])
      save(trip, from: feb(10), one_day: true, notes: "New gate")
      expect(TripRevision.where(trip_id: trip.id, one_day: true)).to be_empty
      expect_all_well
    end

    it "gives the price of that day to every date when nothing else changes" do
      trip = series(price: 100, price_basis: "trip")
      save(trip, from: feb(10), one_day: true, price: 150)
      expect([ 1, 10, 26 ].map { run(trip, feb(it)).price }).to eq([ 150, 150, 150 ])
      expect(TripRevision.where(trip_id: trip.id).count).to eq(1)
    end

    it "never changes the days it runs" do
      expect { save(series, from: feb(10), one_day: true, days: [ 1, 2 ]) }.to raise_error(ApplicationService::Error, /Pick From Date/)
    end

    it "needs a day the trip runs" do
      expect { save(series, from: feb(13), one_day: true, notes: "x") }.to raise_error(ApplicationService::Error, /does not run on/)
    end
  end

  describe "a one-off trip" do
    it "has no Which Days, also when the edit makes it one" do
      trip = series(days: [], end_mode: "none", ends_on: nil, price_basis: "trip")
      expect { save(trip, from: feb(1), one_day: true, notes: "x") }.to raise_error(ApplicationService::Error, /runs once/)
      expect(save(trip, from: feb(9), notes: "x")).to have_attributes(from: feb(1), split: false)
      expect { save(series, from: feb(10), days: [], end_mode: "none") }.to raise_error(ApplicationService::Error, /runs once/)
    end

    it "has one revision, moved to another date too (its run goes with it)" do
      trip = series(days: [], end_mode: "none", ends_on: nil, price_basis: "trip")
      save(trip, from: nil, starts_on: feb(9), start_time: "09:00", end_time: "10:00", stop_times_set: false)
      expect(TripRevision.where(trip_id: trip.id).pluck(:valid_from, :start_time)).to eq([ [ feb(9), 540 ] ])
      expect(TripOccurrence.where(trip_id: trip.id).pluck(:date)).to eq([ feb(9) ])
    end
  end

  describe "a shuttle" do
    let(:trip) do
      Trips::Save.call(trip: Trip.new, user:, attributes: {
        kind: "corporate_shuttle", client: create(:client), route_label: "MBC", starts_on: feb(1), days: [ 1, 2, 3, 4, 5 ], end_mode: "never", vehicles_count: 1,
        stops_attributes: [ stop("Bishan", 0), stop("MBC", 1) ], vehicle_requirements_attributes: [ { vehicle_type_id: vehicle_type("van").id, count: 1 } ],
        runs_attributes: [ { direction: 1, position: 0, times: %w[08:00 08:30], slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] },
                           { direction: 1, position: 1, times: %w[09:00 09:30] } ],
        price_by: "run", price_table: [ { row: "d1r0", col: "all", amount: 50 }, { row: "d1r1", col: "all", amount: 60 } ]
      }).trip
    end

    def day_of(day) = TripOccurrence.visible.where(trip_id: trip.id, date: feb(day)).includes(:vehicle).order(:start_time)

    it "keeps a timing's id, its bus and its price when one is put in front of it; the report keeps them apart" do
      eight, nine = trip.runs.to_a
      Occurrences::Move.call(occurrence: run(trip, feb(3), trip_run_id: nine.line_id), vehicle: other_bus, scope: "later", user:)
      save(trip, from: feb(10), runs_attributes: [ { direction: 1, position: 0, times: %w[07:00 07:30] }, { id: eight.line_id, position: 1 }, { id: nine.line_id, position: 2 } ],
                 price_table: [ { row: "d1r0", col: "all", amount: 40 }, { row: "d1r1", col: "all", amount: 50 }, { row: "d1r2", col: "all", amount: 60 } ])

      expect(day_of(9).map { [ it.trip_run_id, it.start_time_hm, it.price, it.run_key ] }).to eq([ [ eight.line_id, "08:00", 50, "d1r0" ], [ nine.line_id, "09:00", 60, "d1r1" ] ])
      expect(day_of(10).map { [ it.start_time_hm, it.price, it.vehicle&.plate ] }).to eq([ [ "07:00", 40, nil ], [ "08:00", 50, "PC1111A" ], [ "09:00", 60, "PC2222B" ] ])
      expect(day_of(10).last.trip_run_id).to eq(nine.line_id)

      TripOccurrence.where(trip_id: trip.id, date: [ feb(9), feb(10) ]).find_each do |occ|
        occ.stop_events.create!(company_id: company.id, position: 0, stop_name: "Bishan", arrived_at: occ.starts_at, departed_at: occ.starts_at, boarded: 5, source: "driver_app")
      end
      grid = Reports::Shuttle.new(trip: Trip.find(trip.id), period: "m|2027-02", today: feb(28)).grid(feb(1))
      expect(grid[:rows].map { |r| [ r[:timing][:dep], r[:cells].map { it&.dig(:riders) } ] }).to eq([ [ "07:00", [ nil, 5 ] ], [ "08:00", [ 5, 5 ] ], [ "09:00", [ 5, 5 ] ] ])
      expect(grid[:rows].map { it[:timing][:key] }.uniq.size).to eq(3)
      expect_all_well
    end

    it "keeps a timing taken off for the runs before, and brings it back the day after a One Day change" do
      nine = trip.runs.last
      save(trip, from: feb(10), one_day: true, runs_attributes: [ { id: nine.line_id, _destroy: true } ], price_table: [ { row: "d1r0", col: "all", amount: 50 } ])
      expect([ 9, 10, 11 ].map { day_of(it).count }).to eq([ 2, 1, 2 ])
      expect(TripRunLine.exists?(nine.line_id)).to be(true)
      expect_all_well
    end
  end

  it "copies a stop's photos with the revision, each with its own file" do
    trip = series
    photo = stops_of(trip).first.photos.create!(company_id: company.id, position: 0, file: Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/photo.png"), "image/png"))
    save(trip, from: feb(10), notes: "New gate")
    copy = stops_of(trip, feb(10)).first.photos.sole
    expect(copy.id).not_to eq(photo.id)
    expect(File).to exist(copy.file.path)
    copy.destroy!
    expect(File).to exist(photo.reload.file.path)
  end
end
