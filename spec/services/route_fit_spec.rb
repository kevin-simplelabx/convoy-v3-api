require "rails_helper"

# RouteFit (V4-C2): ported from the prototype's tests (logic/tests.js) with a stubbed Roads.matrix.
RSpec.describe RouteFit do
  let(:school) { [ 1.3188, 103.9173 ] }
  let(:limits) { { arr_from: 420, arr_to: 440, hard_cap: 60 } }

  def routes(free, end_at = 435)
    [ { id: 1, label: "AM 4", free:, start: nil, end: end_at,
        stops: [ { name: "Blk 101", ll: [ 1.3300, 103.9400 ], tm: 400, n: 5, postals: [ "460101" ] },
                 { name: "Blk 120", ll: [ 1.3270, 103.9330 ], tm: 410, n: 6, postals: [ "460120" ] } ] } ]
  end

  def home(ll, postal) = { ll:, postal: }

  # Every pair is `minutes` by road; `straight` marks the legs with no road answer.
  def stub_matrix(minutes: 4.0, straight: false)
    allow(Roads).to receive(:matrix) do |points|
      n = points.size
      grid = ->(v) { Array.new(n) { |i| Array.new(n) { |j| i == j ? (v == :sl ? false : 0.0) : v == :sl ? straight : minutes } } }
      { km: grid.(1.0), min: grid.(minutes), straight_line: grid.(:sl), straight_line_legs: straight ? n * (n - 1) : 0 }
    end
  end

  def check(ll, postal, rts, **) = described_class.fit(session: "AM", home: home(ll, postal), school:, p: limits, routes: rts, **)

  before { stub_matrix }

  it "fits a child from the same block without any road call" do
    f = check([ 1.3301, 103.9401 ], "460101", routes(3))
    expect([ f[:kind], f[:stop] ]).to eq([ "fits", "Blk 101" ])
    expect(Roads).not_to have_received(:matrix)
    expect(f).to include(travel_times: "road", straight_line_legs: 0)
  end

  it "makes a nearby block a new stop and says who is affected" do
    f = check([ 1.3290, 103.9370 ], "460130", routes(3))
    expect(f[:kind]).to eq("new")
    expect(f[:delta]).to be_positive
    expect(f[:impact].first).to start_with("6 children picked up")
    expect(f).to include(travel_times: "road", straight_line_legs: 0)
  end

  it "asks for the road matrix once per check" do
    check([ 1.3290, 103.9370 ], "460130", routes(3))
    expect(Roads).to have_received(:matrix).once
  end

  it "is Bus Full with no seat and New Area when far away" do
    expect(check([ 1.3290, 103.9370 ], "460130", routes(0))[:kind]).to eq("full")
    allow(Roads).to receive(:matrix) do |points| # 3 min a km, so a far home cannot make the window
      mins = points.map { |a| points.map { |b| (Roads.straight_km(a, b) * 3).round(1) } }
      { km: mins, min: mins, straight_line: points.map { Array.new(points.size, false) }, straight_line_legs: 0 }
    end
    expect(check([ 1.4400, 103.8000 ], "730001", routes(3))[:kind]).to eq("area")
  end

  it "picks the first children up earlier when the detour passes the window end" do
    f = check([ 1.3290, 103.9370 ], "460130", routes(3, 440))
    expect(f[:kind]).to eq("new")
    expect(f[:impact].any? { it.match?(/picked up \d+ min earlier/) }).to be(true)
    expect(Clock.hm(f[:x][:arr].round)).to eq("07:20")
  end

  it "scales the road minutes by the route's pace" do
    slow = check([ 1.3290, 103.9370 ], "460130", routes(3))[:delta]
    stub_matrix(minutes: 8.0)
    expect(check([ 1.3290, 103.9370 ], "460130", routes(3))[:delta]).not_to eq(slow)
  end

  it "uses the straight line when the road service has no answer, and counts the legs" do
    stub_matrix(straight: true)
    f = check([ 1.3290, 103.9370 ], "460130", routes(3))
    expect(f[:kind]).to eq("new")
    expect(f).to include(travel_times: "estimate")
    expect(f[:straight_line_legs]).to be_positive
  end

  it "falls back to counted estimates when the matrix call raises" do
    allow(Roads).to receive(:matrix).and_raise(Faraday::ConnectionFailed, "down")
    f = check([ 1.3290, 103.9370 ], "460130", routes(3))
    expect(f).to include(kind: "new", travel_times: "estimate")
  end

  it "has no map location → New Area" do
    expect(check(nil, "460130", routes(3))).to include(kind: "area", why: "No map location for the address")
  end
end
