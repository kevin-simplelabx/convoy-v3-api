require "rails_helper"

# V9-C2: the change list, ported from logic/tests.js ("edit trip: ..."), with the prototype's words.
RSpec.describe RouteChanges::Diff do
  def student(id, name, phone) = { id:, name:, class: "P1", family: phone }
  def at(hm) = hm && Clock.minutes(hm)
  def stop(name, time, *riders) = { id: nil, name:, time: at(time), riders: }

  let(:school_run) do
    { kind: "school_run", repeats: true, days: [ 1, 2, 3, 4, 5 ], stops: [
      stop("A", "07:15", student("1", "Ann", "91"), student("2", "Ben", "91")), stop("B", "07:24", student("3", "Cai", "93")),
      stop("C", "07:38", student("4", "Dan", "94")), stop("School", "08:00")
    ] }
  end

  # The shape after an edit, compared with the one before; lines as "kind/text/was/note" (24-hour, as the JS tests).
  def edited(before = school_run)
    after = before.deep_dup
    yield after
    described_class.call(before.as_json, after.as_json)
  end

  def lines(result) = RouteChangeText.lines(result.items, "24").map { it.values_at(:kind, :text, :was, :note).compact.join("/") }

  it "finds nothing when nothing changed" do
    expect(edited { }).to have_attributes(items: [], families: 0)
  end

  it "lists an earlier start, a stop moved, a new student and one who leaves; counts each parent once" do
    result = edited do |s|
      s[:stops][0].merge!(time: at("07:10"), name: "A2")
      s[:stops][1][:riders] << student("9", "Ivy", "99")
      s[:stops][2][:riders] = []
    end
    expect(lines(result)).to eq([ "time/Start 07:10/07:15/5 min earlier", "stop_moved/A2/A/Stop moved", "joins/Ivy P1/New student, B", "leaves/Dan P1/Leaves" ])
    expect(result.families).to eq(2)
    expect(result.riders.keys).to eq(%w[1 2 9])
  end

  it "says every stop moved by the same minutes in one line" do
    result = edited { |s| %w[07:05 07:14 07:28 07:50].each_with_index { |t, i| s[:stops][i][:time] = at(t) } }
    expect(lines(result)).to eq([ "time/Start 07:05/07:15/Every stop 10 min earlier" ])
    expect(result.families).to eq(3)
  end

  it "tells stop times apart when they move by different minutes" do
    result = edited { |s| %w[07:15 07:20 07:30 08:00].each_with_index { |t, i| s[:stops][i][:time] = at(t) } }
    expect(lines(result)).to eq([ "time/Stop 2, 07:20/07:24/4 min earlier", "time/Stop 3, 07:30/07:38/8 min earlier" ])
  end

  it "lists a stop added, and one taken off whose student moves" do
    expect(lines(edited { |s| s[:stops].insert(1, stop("X", "07:20")) })).to eq([ "stop_added/X/New stop, 07:20" ])
    taken_off = edited do |s|
      gone = s[:stops].delete_at(1)
      s[:stops][1][:riders] << gone[:riders].first
    end
    expect(lines(taken_off)).to eq([ "stop_removed/B/Stop taken off", "moves/Cai P1/Changes stop, to C" ])
  end

  it "lists stops in another order" do
    result = edited do |s|
      s[:stops][1], s[:stops][2] = s[:stops][2], s[:stops][1]
      s[:stops][1][:time] = at("07:24")
      s[:stops][2][:time] = at("07:38")
    end
    expect(lines(result).grep(/^order/).size).to eq(1)
  end

  it "lists shuttle runs moved, added and taken off" do
    shuttle = ->(*starts) { { kind: "corporate_shuttle", repeats: true, days: [ 1 ], stops: [], both_ways: false, runs: { "1" => starts.map { |t| [ at(t), at(t) + 20 ] }, "2" => [] } } }
    diff = ->(*starts) { lines(described_class.call(shuttle.("08:00", "09:00").as_json, shuttle.(*starts).as_json)) }
    expect(diff.("08:00", "09:15")).to eq([ "run/09:15 run/09:00/15 min later" ])
    expect(diff.("08:00", "09:00", "10:00")).to eq([ "run_added/10:00 run/New" ])
    expect(diff.("09:00")).to eq([ "run_removed/08:00 run/Taken off" ])
    expect(diff.("08:15", "09:00", "10:00")).to eq([ "run/08:15 run/08:00/15 min later", "run_added/10:00 run/New" ])
  end

  it "names the direction of a two-way shuttle, and a run whose first time stays" do
    before = { kind: "corporate_shuttle", repeats: true, days: [ 1 ], stops: [], both_ways: true, runs: { "1" => [ [ 480, 500 ] ], "2" => [ [ 1080, 1100 ] ] } }
    after = before.merge(runs: { "1" => [ [ 480, 510 ] ], "2" => [ [ 1090, 1110 ] ] })
    expect(lines(described_class.call(before.as_json, after.as_json))).to eq([ "run_times/08:00 run/Direction 1, Stop times changed", "run/18:10 run/18:00/Direction 2, 10 min later" ])
  end

  it "says days and dates in words" do
    expect([ [ 1, 2, 3, 4, 5 ], [ 5, 1 ], [ 0, 1, 2, 3, 4, 5, 6 ] ].map { RouteChangeText.days(it) }).to eq([ "Mon to Fri", "Mon, Fri", "Every day" ])
    expect(lines(edited { |s| s[:days] = [ 1, 3 ] })).to eq([ "days/Mon, Wed/Mon to Fri/Days it runs" ])
    once = { kind: "ad_hoc", repeats: false, date: "2027-02-08", days: [], stops: [] }
    expect(lines(described_class.call(once.as_json, once.merge(date: "2027-02-10").as_json))).to eq([ "date/Wed 10 Feb/Mon 8 Feb/New date" ])
  end

  it "lists hours, standby, flight and notes" do
    trip = ->(kind, **more) { { kind:, repeats: false, date: "2027-02-08", days: [], stops: [], **more }.as_json }
    expect(lines(described_class.call(trip.("disposal", hours: 4.0), trip.("disposal", hours: 5.5)))).to eq([ "hours/5.5 hours/4 hours/How long" ])
    expect(lines(described_class.call(trip.("ad_hoc", standby: nil, notes: nil), trip.("ad_hoc", standby: { place: nil, minutes: 10 }, notes: "Gate B"))))
      .to eq([ "standby/At the first stop, 10 min before/Standby", "notes/Notes/Added" ])
    expect(lines(described_class.call(trip.("ad_hoc", standby: { place: "Bay 4", minutes: 15 }, notes: "a"), trip.("ad_hoc", notes: "b"))))
      .to eq([ "standby/No standby/Bay 4, 15 min before/Standby", "notes/Notes/Changed" ])
    expect(lines(described_class.call(trip.("airport_transfer", flight: { flight_number: "SQ1", flight_time: 600 }), trip.("airport_transfer", flight: { flight_number: "SQ3", flight_time: 660 }))))
      .to eq([ "flight/SQ3/SQ1/Flight", "flight/11:00/10:00/Flight time" ])
  end

  it "sums a change up in one line" do
    result = edited do |s|
      s[:stops][0][:time] = at("07:10")
      s[:stops][1][:riders] << student("9", "Ivy", "99")
      s[:stops][2][:riders] = []
    end
    expect(RouteChangeText.summary(result.items)).to eq("1 new student, 1 leaves, new times")
  end
end
