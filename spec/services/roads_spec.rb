require "rails_helper"

# Roads (V4-C1): OSRM answers (stubbed with Faraday's test adapter), the 30-day cache, the declared straight line.
RSpec.describe Roads do
  let(:a) { [ 1.30000, 103.80000 ] }
  let(:b) { [ 1.35000, 103.85000 ] }
  let(:c) { [ 1.40000, 103.90000 ] }
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:calls) { [] }

  before do
    ENV["OSRM_URL"] = "http://osrm.test"
    osrm = Roads::Osrm.new
    osrm.instance_variable_set(:@connection, Faraday.new(url: "http://osrm.test") { it.adapter :test, stubs })
    described_class.reset!
    described_class.client = osrm
  end

  after do
    ENV.delete("OSRM_URL")
    described_class.reset!
  end

  def route_ok(distance: 7500, duration: 600)
    stubs.get(%r{/route/v1/driving/}) do |env|
      calls << env.url.path
      [ 200, {}, { code: "Ok", routes: [ { distance:, duration: } ] }.to_json ]
    end
  end

  describe ".legs" do
    it "answers road km and minutes, and keeps the answer" do
      route_ok
      leg = described_class.legs([ [ a, b ] ]).first
      expect(leg).to eq(km: 7.5, min: 10.0, straight_line: false)
      expect(RoadLeg.count).to eq(1)
      expect(described_class.legs([ [ a, b ] ]).first).to eq(leg)
      expect(calls.size).to eq(1)
    end

    it "asks OSRM again for a leg older than 30 days" do
      route_ok
      described_class.legs([ [ a, b ] ])
      RoadLeg.update_all(fetched_at: 31.days.ago)
      described_class.legs([ [ a, b ] ])
      expect(calls.size).to eq(2)
      expect(RoadLeg.purge).to eq(0)
    end

    it "rounds pins to 5 decimals for the cache" do
      route_ok
      described_class.legs([ [ a, b ] ])
      described_class.legs([ [ [ 1.300001, 103.800002 ], b ] ])
      expect(calls.size).to eq(1)
    end

    it "falls back to the straight line at 30 km/h, declared" do
      stubs.get(%r{/route/}) { [ 500, {}, "{}" ] }
      leg = described_class.legs([ [ a, b ] ]).first
      expect(leg[:straight_line]).to be(true)
      expect(leg[:min]).to eq((leg[:km] / 30 * 60).round(1))
      expect(RoadLeg.count).to eq(0)
    end

    it "does not call a failed OSRM again for 2 minutes" do
      stubs.get(%r{/route/}) { |env| calls << env.url.path; [ 500, {}, "{}" ] }
      described_class.legs([ [ a, b ] ])
      described_class.legs([ [ b, c ] ])
      expect(calls.size).to eq(1)
      described_class.down_until = Process.clock_gettime(Process::CLOCK_MONOTONIC) - 1
      described_class.legs([ [ b, c ] ])
      expect(calls.size).to eq(2)
    end

    it "uses the straight line, with no call, when OSRM_URL is not set" do
      ENV.delete("OSRM_URL")
      expect(described_class.legs([ [ a, b ] ]).first[:straight_line]).to be(true)
      expect(calls).to be_empty
    end

    it "gives nil without a pin and zero for the same point" do
      expect(described_class.legs([ [ a, nil ], [ nil, nil ], [ a, a ] ])).to eq([ nil, nil, { km: 0.0, min: 0.0, straight_line: false } ])
    end

    it "treats a pair with no road as a straight line that is not cached" do
      stubs.get(%r{/route/}) { [ 200, {}, { code: "NoRoute" }.to_json ] }
      expect(described_class.legs([ [ a, b ] ]).first[:straight_line]).to be(true)
      expect(RoadLeg.count).to eq(0)
    end
  end

  describe ".total" do
    it "sums legs, leaves out the nil ones and counts the straight-line legs" do
      legs = [ { km: 1.5, min: 3.0, straight_line: false }, { km: 2.0, min: 4.0, straight_line: true }, nil ]
      expect(described_class.total(legs)).to eq(km: 3.5, min: 7.0, legs: 2, straight_line_legs: 1)
    end
  end

  describe ".matrix" do
    def table_ok
      stubs.get(%r{/table/v1/driving/}) do |env|
        calls << env.url.to_s
        n = env.params["sources"].split(";").size
        m = env.params["destinations"].split(";").size
        [ 200, {}, { code: "Ok", durations: Array.new(n) { Array.new(m, 120) }, distances: Array.new(n) { Array.new(m, 2000) } }.to_json ]
      end
    end

    it "fills the matrix from one /table call and caches every cell" do
      table_ok
      m = described_class.matrix([ a, b, nil, c ])
      expect(m[:km][0][1]).to eq(2.0)
      expect(m[:min][0][3]).to eq(2.0)
      expect(m[:km][0][0]).to eq(0.0)
      expect(m[:km][2]).to all(be_nil)
      expect(m[:km].map { it[2] }).to all(be_nil)
      expect(m[:straight_line_legs]).to eq(0)
      expect(calls.size).to eq(1)
      described_class.matrix([ a, b, c ])
      expect(calls.size).to eq(1)
    end

    it "asks only the missing cells" do
      table_ok
      described_class.matrix([ a, b ])
      described_class.matrix([ a, b, c ])
      expect(calls.size).to eq(2)
    end

    it "splits big point sets into blocks of at most 45 x 45" do
      table_ok
      points = Array.new(100) { |i| [ 1.2 + (i * 0.001), 103.8 ] }
      m = described_class.matrix(points)
      expect(calls.size).to eq(9)
      expect(m[:straight_line_legs]).to eq(0)
    end

    it "answers only the legs asked for, from /table and the cache" do
      table_ok
      legs = described_class.pairs([ [ a, b ], [ b, c ], [ a, a ], [ a, nil ] ])
      expect(legs.keys).to eq([ [ a, b ], [ b, c ] ])
      expect(legs[[ a, b ]]).to eq(km: 2.0, min: 2.0, straight_line: false)
      expect(described_class.pairs([ [ b, c ] ]).size).to eq(1)
      expect(calls.size).to eq(1)
    end

    it "marks straight-line cells when OSRM fails" do
      stubs.get(%r{/table/}) { [ 503, {}, "{}" ] }
      m = described_class.matrix([ a, b ])
      expect(m[:straight_line_legs]).to eq(2)
      expect(m[:straight_line][0][1]).to be(true)
      expect(m[:min][0][1]).to eq(described_class.legs([ [ a, b ] ]).first[:min])
    end
  end

  describe ".geometry" do
    it "asks /route through every point for the full road line (V6-D1)" do
      stubs.get(%r{/route/v1/driving/}) do |env|
        calls << env.url.to_s
        [ 200, {}, { code: "Ok", routes: [ { distance: 9000, duration: 900, geometry: "_p~iF~ps|U_ulLnnqC" } ] }.to_json ]
      end
      expect(described_class.geometry([ a, b, b, c ])).to eq("_p~iF~ps|U_ulLnnqC")
      expect(calls.first).to include("103.8,1.3;103.85,1.35;103.9,1.4").and include("overview=full")
      expect(RoadLeg.count).to eq(0)
    end

    it "gives no line (never a straight one) when OSRM fails, finds no road or there is one point" do
      stubs.get(%r{/route/}) { [ 400, {}, { code: "NoRoute" }.to_json ] }
      expect(described_class.geometry([ a, b ])).to be_nil
      expect(described_class.geometry([ a ])).to be_nil
      stubs.instance_variable_get(:@stack).clear
      stubs.get(%r{/route/}) { [ 500, {}, "{}" ] }
      expect(described_class.geometry([ a, c ])).to be_nil
      expect(described_class.down_until).to be > Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
