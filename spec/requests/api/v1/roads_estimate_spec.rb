require "rails_helper"

# POST /roads/estimate (V8-C3): the road line and the road time in one call, OSRM stubbed with Faraday's test adapter.
RSpec.describe "Roads estimate" do
  let(:company) { create(:company) }
  let(:stubs) { Faraday::Adapter::Test::Stubs.new }
  let(:calls) { [] }
  let(:a) { { lat: 1.30000, lng: 103.80000 } }
  let(:b) { { lat: 1.35000, lng: 103.85000 } }
  let(:c) { { lat: 1.40000, lng: 103.90000 } }

  before do
    ENV["OSRM_URL"] = "http://osrm.test"
    osrm = Roads::Osrm.new
    osrm.instance_variable_set(:@connection, Faraday.new(url: "http://osrm.test") { it.adapter :test, stubs })
    Roads.reset!
    Roads.client = osrm
    sign_in_as(create(:user, company:))
  end

  after do
    ENV.delete("OSRM_URL")
    ENV.delete("ROAD_TIME_PROVIDER")
    Roads.reset!
  end

  def osrm_ok(duration: 600, distance: 7500)
    stubs.get(%r{/route/v1/driving/}) do |env|
      calls << env.url.to_s
      full = env.params["overview"] == "full"
      route = { distance:, duration: }
      route[:geometry] = "_p~iF~ps|U_ulLnnqC" if full
      [ 200, {}, { code: "Ok", routes: [ route ] }.to_json ]
    end
  end

  def estimate(points, **extra) = post(api_v1_roads_estimate_path, params: { points:, **extra }, as: :json)

  it "needs a signed-in user" do
    reset!
    estimate([ a, b ])
    expect(response).to have_http_status(:unauthorized)
  end

  it "answers the line and the time of the same stops" do
    osrm_ok
    estimate([ a, b, c ], depart_at: "2026-12-30T08:00:00+08:00")
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to include(
      polyline: "_p~iF~ps|U_ulLnnqC", minutes: 20, minutes_road: 20, extra_minutes: 0, missing: [], source: "osrm", traffic: false
    )
    expect(json[:data][:legs]).to eq([ { from: 0, to: 1, minutes: 10.0, km: 7.5 }, { from: 1, to: 2, minutes: 10.0, km: 7.5 } ])
  end

  it "adds 15 minutes for a stop without a pin and names it, the line skips it" do
    osrm_ok
    estimate([ a, nil, b, { lat: nil, lng: nil } ])
    expect(json[:data]).to include(minutes: 40, minutes_road: 10, extra_minutes: 30, missing: [ 1, 3 ], source: "osrm")
    expect(json[:data][:legs]).to eq([ { from: 0, to: 2, minutes: 10.0, km: 7.5 } ])
    expect(json[:data][:polyline]).to be_present
  end

  it "gives no line and only the extra time with fewer than 2 pins" do
    estimate([ a, nil ])
    expect(json[:data]).to include(polyline: nil, minutes: 15, minutes_road: 0, missing: [ 1 ], legs: [])
    estimate([])
    expect(json[:data]).to include(polyline: nil, minutes: 0, missing: [])
  end

  it "falls back to the straight line, declared, when OSRM is down" do
    stubs.get(%r{/route/}) { [ 500, {}, "{}" ] }
    estimate([ a, b ])
    expect(response).to have_http_status(:ok)
    expect(json[:data]).to include(polyline: nil, source: "straight_line", traffic: false)
    expect(json[:data][:minutes_road]).to be_positive
    expect(json[:data][:minutes]).to eq(json[:data][:minutes_road])
  end

  it "keeps the legs in road_legs, so the same stops are not asked twice" do
    osrm_ok
    estimate([ a, b ])
    first = calls.size
    estimate([ a, b ])
    expect(calls.size).to eq(first + 1) # only the line (not cached) is asked again, not the leg
    expect(RoadLeg.count).to eq(1)
  end

  it "uses OSRM when ROAD_TIME_PROVIDER is unknown" do
    ENV["ROAD_TIME_PROVIDER"] = "nope"
    osrm_ok
    estimate([ a, b ])
    expect(json[:data][:source]).to eq("osrm")
  end

  it "answers 422 for a bad stop, a bad depart_at or too many stops" do
    estimate([ a, { lat: "x", lng: 1 } ])
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :fields, 0, :field)).to eq("points")
    estimate([ a, b ], depart_at: "tomorrow morning")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :fields, 0, :field)).to eq("depart_at")
    estimate(Array.new(51) { a })
    expect(json.dig(:error, :code)).to eq("too_many_points")
  end

  describe "limit" do
    around do |ex|
      old = Rack::Attack.cache.store
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      ex.run
    ensure
      Rack::Attack.cache.store = old
    end

    it "allows 30 a minute per user, then 429; another user is not held back" do
      osrm_ok
      30.times { estimate([ a, b ]) }
      expect(response).to have_http_status(:ok)
      estimate([ a, b ])
      expect(response).to have_http_status(:too_many_requests)
      sign_in_as(create(:user, company:))
      estimate([ a, b ])
      expect(response).to have_http_status(:ok)
    end
  end
end
