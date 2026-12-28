require "rails_helper"

# V7-N1: a child with no route, only a ride home, a bus with fewer than 4 stops or a route with no bus never breaks Home,
# School Bus, Live Tracking or child mode; Track Bus only with a bus.
RSpec.describe "Convoy App with no bus" do
  include_context "convoy app child mode"

  before { travel_to Time.zone.local(2026, 11, 3, 6, 40) }

  def api(path, **params) = get(path, params:, headers: app_as(rachel[1]))

  def data_of(path, **params)
    api(path, **params)
    expect(response).to have_http_status(:ok), response.body
    json[:data]
  end

  def school_card = data_of(api_v1_convoy_app_home_path)[:up_next].find { it[:icon] == "school" }
  def rider_card = data_of(api_v1_convoy_app_school_path)[:riders].first
  def live = data_of(live_api_v1_convoy_app_school_path)
  def child_get(path) = get(path, headers: { "Authorization" => "Bearer #{token}" })
  def off_route!(*routes) = within_tenant(company) { SchoolRouteRider.where(rid: "E-1", school_route: routes).destroy_all }

  def expect_every_screen_ok
    data_of(api_v1_convoy_app_activity_path)
    api(rider_bus_api_v1_convoy_app_school_path(ethan.id))
    expect(response).to have_http_status(:ok), response.body
    [ api_v1_convoy_app_child_home_path, api_v1_convoy_app_child_live_path, api_v1_convoy_app_child_stops_path ].each do |path|
      child_get(path)
      expect(response).to have_http_status(:ok), "#{path}: #{response.body}"
    end
  end

  it "a child with no route: a 'no route yet' card, no Track Bus, nothing to track" do
    off_route!(f[:route], f[:pm_route])

    expect(school_card).to include(kind: "school_message", title: "Ethan has no morning route yet")
    expect(rider_card).to include(can_track: false, next_bus_date: nil)
    expect(rider_card[:legs].pluck(:main)).to eq([ "Not on a route yet", "Not on a route yet" ])
    expect(live).to include(state: "none", bus: nil)
    expect_every_screen_ok
  end

  it "a child with only a ride home: no Track Bus, the drop-off leg as usual" do
    off_route!(f[:route])

    expect(school_card).to include(title: "Ethan has no morning route yet")
    expect(rider_card).to include(can_track: false, today: true)
    expect(rider_card[:legs].pluck(:main)).to eq([ "Not on a route yet", "Drop-off | 2:30\u00a0PM" ])
    expect(live).to include(state: "none", bus: nil)
    expect_every_screen_ok
  end

  it "a bus with one stop: Live Tracking shows the child's stop and the school" do
    within_tenant(company) do
      f[:route].stops.where.not(id: f[:stops][2].id).destroy_all
      Occurrences::Sync.call(routes: [ f[:route] ])
    end

    expect(live.dig(:bus, :stops).pluck(:name)).to eq([ "Blk 412 Bedok North", "St. Stephen's School" ])
    expect(school_card).to include(kind: "school_bus")
    expect(rider_card).to include(can_track: true)
    expect_every_screen_ok
  end

  it "a route with no bus yet: no Track Bus, Home opens the School Bus page" do
    within_tenant(company) do
      f[:route].vehicle_changes.destroy_all
      TripOccurrence.where(school_route_id: f[:route].id).update_all(vehicle_id: nil) # rubocop:disable Rails/SkipsModelValidations
    end

    expect(rider_card).to include(can_track: false)
    expect(school_card).to include(kind: "school_bus", open: { kind: "school" })
    expect(live.dig(:bus, :vehicle)).to be_nil
    expect_every_screen_ok
  end

  it "stops with no time yet: no loose separator" do
    within_tenant(company) do
      [ f[:route], f[:pm_route] ].each { it.stops.update_all(scheduled_time: nil) } # rubocop:disable Rails/SkipsModelValidations
    end

    expect(rider_card[:legs].pluck(:main)).to eq(%w[Pick-up Drop-off])
    expect(live.dig(:bus, :eta, :text)).to eq("2 stops away")
    expect_every_screen_ok
    child_get(api_v1_convoy_app_child_home_path)
    expect(json.dig(:data, :leg, :status, :text)).to eq("Pick-up, time to be confirmed")
    expect(json.dig(:data, :after_school, :sub)).to eq("SBA3546K")
  end

  it "offers the Track Bus chip only on an alert that opens the map" do
    expect(AppNotification.new(kind: "school_late", target: "live").chip).to eq("track_bus")
    expect(AppNotification.new(kind: "school_late", target: nil).chip).to be_nil
    expect(AppNotification.new(kind: "school_notice").chip).to eq("school_calendar")
  end
end
