require "rails_helper"

# RouteFit::MoveCheck (V9-R4): the move-check cases of the prototype (logic/tests.js), plus the rules they leave out.
RSpec.describe RouteFit::MoveCheck do
  let(:school) { [ 1.3, 103.9 ] }
  let(:first) do
    { id: 1, label: "AM 1", free: 2, start: 390, end: 420,
      stops: [ stop("a", 0, 390, %w[x]), stop("b", 0.03, 400, %w[m]), stop("c", 0.06, 410, %w[y z]) ] }
  end
  let(:second) { { id: 2, label: "AM 2", free: 0, start: 400, end: 420, stops: [ stop("d", 0.05, 400, %w[w]) ] } }

  def stop(id, x, tm, riders, **) = { id:, name: id, ll: [ 1.3, 103.8 + x ], tm:, riders:, postals: [], ** }

  def check(x = 0.045, lat: 1.3, postal: "", op: "move", rid: "m", session: "AM", p: { hard_cap: 60 }, routes: [ first, second ], **)
    described_class.call(session:, op:, rid:, home: { ll: [ lat, 103.8 + x ], postal: }, stop_name: "New", school:, p:, routes:, **)
  end

  def tags(result) = result[:rows].map { "#{it[:id] || 'new'}#{it[:tag] unless it[:tag] == 'new'}" }

  it "keeps the own bus: on the way costs the others nothing, and the empty stop goes" do
    k = check
    x = k[:list].first
    expect([ k[:best], k[:current][:route], x[:ok], x[:riders_changed], x[:end], tags(x) ]).to eq([ 1, 1, true, 0, 420, %w[a bgone new c] ])
    expect(k[:current]).to include(name: "b", alone: true, tm: 400)
    expect(k[:list].second[:why]).to eq([ { code: "full" } ])
  end

  it "finds a far address too long for every bus" do
    k = check(-0.6)
    expect([ k[:best], k[:list].first[:why].first[:code] ]).to eq([ nil, "long" ])
  end

  it "joins a stop at the same block" do
    first[:stops][2][:postals] = %w[530001]
    x = check(0.06, postal: "S530001")[:list].first
    expect(x).to include(joins_stop: true, stop: "c", riders_changed: 0, tm: 410, cost: 0.0)
    expect(x[:rows].last).to include(id: "c", tag: "join", riders: 3)
  end

  it "takes the place in the order that was picked" do
    x = check(at: { 1 => 0 })[:list].find { it[:id] == 1 }
    expect(tags(x) - %w[bgone]).to eq(%w[new a c])
    expect(x).to include(place: 0, places: 2)
    expect(check(at: { 1 => 99 })[:list].find { it[:id] == 1 }[:place]).to eq(2)
  end

  it "lets another bus win when it fits better" do
    far = first.merge(stops: first[:stops].map { it.merge(ll: [ 1.33, it[:ll][1] ]) })
    k = check(0.05, routes: [ far, second.merge(free: 4) ])
    expect(k[:best]).to eq(2)
  end

  it "keeps the own bus within 3 minutes of the best, and not beyond" do
    routes = [ first, second.merge(free: 4) ]
    k = check(0.05, routes:)
    costs = k[:list].to_h { [ it[:id], it[:cost] ] }
    expect(costs[1]).to be <= costs[2] + described_class::KEEP
    expect(k[:best]).to eq(1)
  end

  it "takes a student who leaves off: the empty stop goes and every time stays" do
    k = check(op: "leave")
    expect(k[:list].sole).to include(current: true, ok: true, free: 3, net: 0.0)
    expect(tags(k[:list].sole)).to eq(%w[a bgone c])
    expect(tags(check(op: "leave", rid: "y")[:list].sole)).to eq(%w[a b cleft])
    expect(check(op: "leave", rid: "nobody")).to include(current: nil, list: [], best: nil)
  end

  it "answers nothing without routes or a home" do
    expect(check(routes: [])[:list]).to be_empty
    expect(described_class.call(session: "AM", op: "join", rid: "n", home: { ll: nil }, school:, p: {}, routes: [ first ])[:list]).to be_empty
  end

  it "counts cost as extra minutes plus student-minutes / 10" do
    x = check(0.045, lat: 1.32, op: "join", rid: "new")[:list].find { it[:id] == 1 }
    moved = x[:rows].sum { it[:change].abs * it[:riders] }
    expect(moved).to be_positive
    expect(x[:cost]).to be_within(0.051).of([ x[:net], 0 ].max + (moved / 10.0))
    expect(x[:free]).to eq(1)
  end

  it "arrives later inside the window when that changes fewer students" do
    crowd = first.merge(stops: [ stop("a", 0, 390, %w[p q r s]), stop("c", 0.06, 410, %w[y]) ])
    late = check(0.08, lat: 1.31, op: "join", rid: "n", routes: [ crowd ], p: { hard_cap: 90, arr_from: 410, arr_to: 435 }, at: { 1 => 2 })[:list].sole
    expect(late[:end]).to be > 420
    expect(late[:riders_changed]).to eq(0)
    same = check(0.08, lat: 1.31, op: "join", rid: "n", routes: [ crowd ], p: { hard_cap: 90, arr_from: 410, arr_to: 420 }, at: { 1 => 2 })[:list].sole
    expect(same).to include(end: 420, riders_changed: 5)
  end

  it "does not let a trip already over the limit get longer" do
    expect(check(0.045, lat: 1.33, op: "join", rid: "n", p: { hard_cap: 20 })[:list].find { it[:id] == 1 }[:why].pluck(:code)).to eq(%w[long])
    expect(check(p: { hard_cap: 20 })[:list].find { it[:id] == 1 }[:ok]).to be(true)
  end

  it "leaves school at the same time in the afternoon" do
    pm = { id: 5, label: "PM 1", free: 3, start: 840, end: 870, stops: [ stop("c", 0.06, 850, %w[y z]), stop("a", 0, 870, %w[x]) ] }
    x = check(0.03, op: "join", rid: "n", session: "PM", routes: [ pm ])[:list].sole
    expect(x).to include(start: 840, start_was: 840, end_was: 870, place: 1)
    expect(x[:tm]).to be_between(850, 870)
  end

  describe "travel times" do
    def legs(min: 4.0, straight: false) = allow(Roads).to receive(:pairs) { |pairs| pairs.to_h { |a, b| [ [ Roads.round(a), Roads.round(b) ], { min:, straight_line: straight } ] } }

    let(:input) { { session: "AM", op: "join", rid: "n", home: { ll: [ 1.31, 103.85 ], postal: "" }, school:, p: { hard_cap: 60 }, routes: [ first, second ] } }

    it "asks once for the legs it needs, and counts none as straight lines" do
      legs
      road = RouteFit::Road.for(input)
      expect(described_class.call(**input, road:)[:straight_line_legs]).to eq(0)
      expect(Roads).to have_received(:pairs).once
    end

    it "counts the legs with no road answer, or all of them when the road service fails" do
      legs(straight: true)
      expect(described_class.call(**input, road: RouteFit::Road.for(input))[:straight_line_legs]).to be_positive
      allow(Roads).to receive(:pairs).and_raise(Faraday::ConnectionFailed, "down")
      expect(described_class.call(**input, road: RouteFit::Road.for(input))[:straight_line_legs]).to be_positive
    end

    it "scales the road minutes by the route's own pace" do
      legs
      slow = described_class.call(**input, road: RouteFit::Road.for(input))[:list].find { it[:id] == 1 }[:net]
      legs(min: 40.0)
      expect(described_class.call(**input, road: RouteFit::Road.for(input))[:list].find { it[:id] == 1 }[:net]).not_to eq(slow)
    end
  end
end
