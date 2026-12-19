require "rails_helper"

# V4-F1: Plan's cost and goal rules, ported from the prototype's logic/tests.js (the 'plan: ...' tests). No database.
RSpec.describe FleetPlan::Rules do
  let(:config) { FleetPlan::Config.default }
  let(:goal) { ->(**attrs) { Struct.new(:target, :stretch_pct, :fixed_monthly, keyword_init: true).new(**attrs) } }

  it "targets by size (15 seats or fewer = small), a bus's own target wins" do
    expect([ 13, 15, 16, 49 ].map { described_class.target(config, nil, it) }).to eq([ 7500, 7500, 10_000, 10_000 ])
    expect(described_class.target(config, goal.(target: 9000.to_d), 13)).to eq(9000)
  end

  it "stretch = target + the company % (default 20); a bus's own % wins, 0 = no stretch" do
    expect(described_class.stretch(config, nil, 13)).to eq(9000)
    expect(described_class.stretch(config.with_settings(stretch_pct: 10), nil, 23)).to eq(11_000)
    expect(described_class.stretch(config.with_settings(stretch_pct: 10), goal.(stretch_pct: 30.to_d), 13)).to eq(9750)
    expect(described_class.stretch(config.with_settings(stretch_pct: 10), nil, 13)).to eq(8250)
    expect(described_class.stretch(config, goal.(stretch_pct: 0.to_d), 13)).to eq(7500)
    expect(described_class.stretch(config, goal.(target: 8000.to_d, stretch_pct: 25.to_d), 13)).to eq(10_000)
  end

  describe ".goals" do
    it "bands and gaps: below break-even, past it, target met, past stretch" do
      g1 = described_class.goals(6500, 3381, 7500, 9000)
      g2 = described_class.goals(3000, 3381, 7500, 9000)
      g3 = described_class.goals(9500, 3381, 7500, 9000)
      expect([ g1[:band], g1[:to_target], g1[:over_break_even] ]).to eq([ "be", 1000, 3119 ])
      expect([ g2[:band], g2[:to_break_even] ]).to eq([ "below", 381 ])
      expect(g3[:band]).to eq("str")
      expect(described_class.goals(7600, 3381, 7500, 9000)[:band]).to eq("tgt")
      expect(g3[:fill]).to be <= 100
      expect(g1[:break_even_pos]).to be < g1[:target_pos]
      expect(g1[:target_pos]).to be < g1[:stretch_pos]
    end

    it "has no break-even mark when no costs are counted, and a stretch under the target is the target" do
      g = described_class.goals(100, 0, 7500, 100)
      expect(g[:break_even_pos]).to be_nil
      expect(g[:stretch_pos]).to eq(g[:target_pos])
    end
  end

  describe ".shared_lines" do
    it "splits each cost over the buses running trips, a line rounded to cents; no bus, no lines" do
      cfg = config.with(shared: [ { id: 1, name: "Rent", amount: 100.to_d }, { id: 2, name: "Software", amount: 800.to_d } ])
      expect(described_class.shared_lines(cfg, 3)).to eq([ { id: 1, name: "Rent", total: 100, split_over: 3, amount: 33.33.to_d },
                                                           { id: 2, name: "Software", total: 800, split_over: 3, amount: 266.67.to_d } ])
      expect(described_class.shared_lines(cfg, 0)).to eq([])
      expect(described_class.shared_lines(config, 2)).to eq([])
    end
  end

  describe ".fixed_standard" do
    it "sample 13-seater: instalment 3200 + insurance 2000/yr + road tax 600/yr; big buses are empty until set" do
      expect(described_class.fixed_standard(config, nil, 13)[:total]).to eq(3416.67)
      expect(described_class.fixed_standard(config, nil, 23)[:total]).to eq(0)
      big = config.with_settings(fixed: { "instalment" => { big: 4500 }, "parking" => { big: 300 } })
      expect(described_class.fixed_standard(big, nil, 23)[:total]).to eq(4800)
    end

    it "a bus's own monthly figure wins" do
      r = described_class.fixed_standard(config, goal.(fixed_monthly: 4000.to_d), 13)
      expect(r).to include(total: 4000, own: true)
      expect(r[:parts]).to eq([ { line: "bus", label: "This bus", amount: 4000, source: "own" } ])
    end

    it "a line set to take records uses the bus's records when it has them, else the standard; standard-only lines ignore records" do
      cfg = config.with_settings(fixed: { "insurance" => { small: 2400, source: "records" }, "gps" => { small: 30 } })
      expect(described_class.fixed_standard(cfg, nil, 13, records: { "insurance" => 150.to_d, "gps" => 99.to_d })).to include(total: 3200 + 150 + 50 + 30, own: false)
      expect(described_class.fixed_standard(cfg, nil, 13, records: {})[:total]).to eq(3200 + 200 + 50 + 30)
      parts = described_class.fixed_standard(cfg, nil, 13, records: { "insurance" => 150.to_d })[:parts]
      expect(parts.find { it[:line] == "insurance" }).to include(amount: 150, source: "records")
    end

    it "a records line with nothing recorded falls back to the standard, and a rented bus counts its rental as the instalment" do
      cfg = config.with_settings(fixed: { "road_tax" => { source: "records" } })
      expect(described_class.fixed_standard(cfg, nil, 13, records: {})[:total]).to eq(3416.67)
      r = described_class.fixed_standard(config, nil, 13, records: { "instalment" => 2800.to_d }, rental: true)
      expect(r[:parts].first).to include(line: "instalment", label: "Rental", amount: 2800, source: "rental")
      expect(r[:total]).to eq(2800 + 166.67 + 50)
    end
  end

  describe ".per_km" do
    it "energy and maintenance by energy type and size; petrol and unknown cost as diesel" do
      expect(described_class.per_km(config, "electric", 13)).to include(energy: 0.12, maintenance: 0.05, type: "electric")
      expect(described_class.per_km(config, "hybrid", 40)).to include(energy: 0.45, maintenance: 0.12)
      expect(described_class.per_km(config, "petrol", 13)).to include(energy: 0.35, maintenance: 0.08, type: "diesel")
      expect(described_class.per_km(config, nil, 23)).to include(energy: 0.6, maintenance: 0.12, type: "diesel")
    end

    it "uses the company's own rate" do
      cfg = config.with_settings(rates: { "hybrid" => { big: { energy: 0.5, maintenance: 0.1 } } })
      expect(described_class.per_km(cfg, "hybrid", 40)).to include(energy: 0.5, maintenance: 0.1)
    end
  end

  describe ".ends" do
    # every leg between two different places: 15 km, 22 minutes (+ 5 to get going); the same place: nothing
    let(:roads) do
      Module.new do
        def self.legs(pairs) = pairs.map { |a, b| a && b ? (a == b ? { km: 0.0, min: 0.0, straight_line: false } : { km: 15.0, min: 22.0, straight_line: false }) : nil }
      end
    end
    let(:home) { [ 1.33, 103.93 ] }
    let(:items) do
      [ { start: 480, end: 540, from: [ 1.30, 103.85 ], to: [ 1.28, 103.85 ] }, { start: 420, end: 470, from: home, to: home } ]
    end

    it "first leg from the parking place to the earliest trip, last leg home after the latest" do
      e = described_class.ends(home, items, roads:)
      expect([ e[:out][:km], e[:out][:leave], e[:back][:km], e[:back][:home], e[:unknown], e[:straight_line_legs] ]).to eq([ 0, 415, 15, 567, 0, 0 ])
      expect(e[:km]).to eq(15)
    end

    it "no parking place or no trips = no legs" do
      expect(described_class.ends(nil, items, roads:)).to be_nil
      expect(described_class.ends(home, [], roads:)).to be_nil
    end

    it "a trip place with no map pin leaves its leg unknown (not counted)" do
      e = described_class.ends(home, [ { start: 480, end: 540, from: nil, to: [ 1.28, 103.85 ] } ], roads:)
      expect(e[:out]).to include(km: nil, leave: nil)
      expect([ e[:unknown], e[:km] ]).to eq([ 1, 15 ])
    end
  end

  # V4-F2: the board rules (logic/plan.js gap, day, tripKm, fit). The cases are shared with the FE's port of Convoy.plan.fit:
  # .api-documents/convoy-os/plan-fit-cases.json.
  describe "board rules (shared cases)" do
    cases = JSON.parse(Rails.root.join(".api-documents/convoy-os/plan-fit-cases.json").read, symbolize_names: true)

    # "fake": 15 km / 22 min between two different points, no answer for a point at latitude 9; "none": no answer at all
    def roads_for(kind)
      Module.new do
        define_singleton_method(:legs) do |pairs|
          pairs.map { |a, b| kind == "none" || a[0] == 9 || b[0] == 9 ? nil : { km: 15.0, min: 22.0, straight_line: false } }
        end
      end
    end

    def item(h) = h.slice(:key, :start, :end, :from, :to, :pax)

    cases[:gap].each do |c|
      it "gap: #{c[:name]}" do
        g = described_class.gap(item(c[:a]), item(c[:b]), roads: roads_for(c[:roads]))
        expected = c[:expect].except(:km_rounded)
        expect(g.slice(*expected.keys)).to eq(expected)
        expect(g[:km].round).to eq(c[:expect][:km_rounded]) if c[:expect].key?(:km_rounded)
      end
    end

    cases[:day].each do |c|
      it "day: #{c[:name]}" do
        d = described_class.day(c[:items].map { item(it) }, roads: roads_for(c[:roads]))
        e = c[:expect]
        expect([ d[:list].map { it[:item][:key] }, d[:clashes], d[:empty_km], d[:unknown], d[:straight_line_legs] ])
          .to eq([ e[:order], e[:clashes], e[:empty_km], e[:unknown], e[:straight_line_legs] ])
      end
    end

    cases[:fit].each do |c|
      it "fit: #{c[:name]}" do
        by_vehicle = c[:by_vehicle].to_h { |vid, list| [ vid.to_s, list.map { item(it) } ] }
        ranked = described_class.fit(item(c[:item]), by_vehicle, c[:buses].map { { id: it[:id], seats: it[:seats] } }, roads: roads_for(c[:roads]))
        expect(ranked.map { "#{it[:vehicle_id]}:#{it[:verdict]}" }).to eq(c[:expect])
        c[:expect_detail].each do |vid, want|
          f = ranked.find { it[:vehicle_id] == vid.to_s }
          got = { clash: f[:clash]&.dig(:key), before_spare: f[:before]&.dig(:spare), after_spare: f[:after]&.dig(:spare),
                  extra_km: f[:extra_km], spare: f[:spare].abs == 999 ? nil : f[:spare] }
          expect(got.slice(*want.keys)).to eq(want), "bus #{vid}"
        end
      end
    end

    it "trip km from road legs; a leg with no road answer is a straight line and counted; under two stops on the map = nil" do
      roads = roads_for("fake")
      expect(described_class.trip_km([ [ 1, 1 ], [ 1, 2 ], [ 1, 3 ] ], roads:)).to eq(km: 30.0, straight_line_legs: 0)
      sl = described_class.trip_km([ [ 1, 1 ], [ 9, 9 ] ], roads:)
      expect([ sl[:straight_line_legs], sl[:km].positive? ]).to eq([ 1, true ])
      expect(described_class.trip_km([ [ 1, 1 ], nil ], roads:)).to be_nil
    end
  end
end
