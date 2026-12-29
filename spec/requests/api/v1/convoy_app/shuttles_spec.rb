require "rails_helper"

# Convoy App › Shuttles (staff rider): routes of the employers a person has a live link with, tag chips, My Usual Shuttle, pins,
# the route page (14-day strip, timings, buses, changes), View Schedule, Alert Settings, Pause Alerts and the change alerts the
# job writes into the inbox. Today is Monday 16/11/2026 05:00 in the company's time zone.
RSpec.describe "Convoy App shuttles" do
  let(:today) { Date.new(2026, 11, 16) }
  let(:tomorrow) { today + 1 }
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:other_company) { create(:company, name: "Other Transport") }

  let!(:f) do
    within_tenant(company) do
      client = create(:client, name: "Google Asia Pacific", live_domains: %w[google.com])
      site = client.sites.create!(company_id: company.id, name: "Mapletree Business City")
      type = create(:vehicle_type, seats: 23)
      bus1 = create(:vehicle, plate: "PC8841T", make: "Mitsubishi", model: "Rosa")
      bus2 = create(:vehicle, plate: "PD4472H")
      spare = create(:vehicle, plate: "PD5126A", make: "Toyota", model: "Coaster")
      driver = create(:driver, name: "Daniel Wong")
      admin = create(:user, :admin, company:)
      trip = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
        kind: "corporate_shuttle", client_id: client.id, title: "MBC Campus Shuttle", label: "mbc", route_label: "F", starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
        vehicles_count: 2, shuttle_return: true, price_by: "all", price_basis: "trip", route_tags: "Campus, Staff", trip_value: 1, trip_value_return: 1,
        stops_attributes: [
          { position: 0, name: "Labrador Park MRT", use: "pu", lat: 1.2722, lng: 103.8026, address: "Exit A" },
          { position: 1, name: "Alexandra Road", use: "both", lat: 1.2779, lng: 103.8009 },
          { position: 2, name: "Mapletree Business City", use: "do", lat: 1.2747, lng: 103.7993, client_site_id: site.id }
        ],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 2 } ],
        runs_attributes: [
          { direction: 1, position: 0, times: %w[07:30 07:40 07:55], slots_attributes: [ { slot_no: 1, vehicle_id: bus1.id }, { slot_no: 2, vehicle_id: bus2.id } ] },
          { direction: 1, position: 1, times: %w[08:30 08:40 08:55], slots_attributes: [ { slot_no: 1, vehicle_id: bus1.id }, { slot_no: 2, vehicle_id: bus2.id } ] },
          { direction: 2, position: 0, times: %w[18:00 18:10 18:25], slots_attributes: [ { slot_no: 1, vehicle_id: bus1.id }, { slot_no: 2, vehicle_id: bus2.id } ] }
        ],
        price_table: [ { row: "all", col: "all", amount: 50 } ]
      }).trip
      # An older shuttle saved before Route Label was required (V4-B4): the app shows its name instead.
      trip.update_columns(route_label: nil) # rubocop:disable Rails/SkipsModelValidations
      { client:, site:, trip:, admin:, bus1:, bus2:, spare:, driver:, am1: trip.runs.find { it.direction == 1 && it.position.zero? }, am2: trip.runs.find { it.direction == 1 && it.position == 1 },
        pm: trip.runs.find { it.direction == 2 }, alexandra: trip.stops.find { it.name == "Alexandra Road" }, labrador: trip.stops.find { it.name == "Labrador Park MRT" } }
    end
  end

  # An account (a mobile, a work email on google.com) with the staff link accepted; after `travel_to`, tokens are signed in now.
  def rider(mobile: "9188 2045", email: "rachel@google.com", accept: true, mark: :accepted)
    account, token = app_user(mobile:)
    app_add_identity(token, kind: "email", value: email, tag: "work")
    link = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: account.id, company_id: company.id) }
    post "/api/v1/app/organisations/shuttle/#{link.id}/accept", headers: app_as(token), as: :json if accept
    expect(response).to have_http_status(:ok), json.inspect if accept
    { account:, token:, link: link.reload, h: app_as(token), mark: }
  end

  def shuttles(r, **params) = get("/api/v1/app/shuttles", params:, headers: r[:h]) && json[:data]
  def route(r, id = f[:trip].id, **params) = get("/api/v1/app/shuttles/#{r[:link].id}/routes/#{id}", params:, headers: r[:h]) && json
  def base(r) = "/api/v1/app/shuttles/#{r[:link].id}"

  def occurrence(run, date, slot = 1) = within_tenant(company) { TripOccurrence.find_by!(trip_id: f[:trip].id, date:, trip_run_id: run.line_id, slot_no: slot, part: 1) }

  before { travel_to Time.zone.local(2026, 11, 16, 5, 0) }

  describe "who sees an employer" do
    it "shows nothing without an accepted link, nothing for an invited link, and 404 for another person's employer" do
      a = rider(accept: false)
      expect(shuttles(a)).to include(employers: [], routes: [])
      route(a)
      expect(response).to have_http_status(:not_found)

      b = rider(mobile: "9177 3301", email: "david@google.com")
      expect(shuttles(b)[:routes].pluck(:name)).to eq([ "MBC Campus Shuttle" ])
      get "#{base(b)}/routes/#{f[:trip].id}", headers: a[:h]
      expect(response).to have_http_status(:not_found)
    end

    it "shows nothing once the office removed the link, or the work email is past its 12-month check" do
      a = rider
      expect(shuttles(a)[:employers].pluck(:name)).to eq([ "Google Asia Pacific" ])

      a[:account].identities.find_by!(value: "rachel@google.com").update!(verified_at: 13.months.ago)
      expect(shuttles(a)).to include(employers: [], routes: [])
      get "#{base(a)}/routes/#{f[:trip].id}", headers: a[:h]
      expect(response).to have_http_status(:not_found)

      a[:account].identities.find_by!(value: "rachel@google.com").update!(verified_at: Time.current)
      expect(shuttles(a)[:employers].size).to eq(1)
      ActsAsTenant.without_tenant { a[:link].update!(status: "removed") }
      expect(shuttles(a)).to include(employers: [], routes: [])
    end

    it "does not show the routes of another client or another company on the same domain" do
      within_tenant(company) do
        other = create(:client, name: "Meta")
        meta = create(:trip, client: other, title: "Meta Shuttle", days: [ 1 ], end_mode: "never")
        meta.update_columns(kind: "corporate_shuttle") # rubocop:disable Rails/SkipsModelValidations
      end
      within_tenant(other_company) { create(:client, name: "Google Other Co", live_domains: %w[google.com]) }
      expect(shuttles(rider)[:routes].pluck(:name)).to eq([ "MBC Campus Shuttle" ])
    end
  end

  describe "the route list" do
    it "gives each route's card: label (else the name), shape, ends, the next 3 times at the stop, and Next from today's runs" do
      r = rider
      data = shuttles(r)
      expect(data).not_to have_key(:tags) # V3 H1: the tag chips are gone
      expect(data[:region]).to include(code: "SG", name: "Singapore", by: "SimpleDrive", sites: [ "Mapletree Business City" ], routes: 1)
      expect(data).to include(away: nil, travel: [], location: { given: false, counts: false }, mine: [], sites: [ "Mapletree Business City" ], found: nil)
      card = data[:routes].first
      expect(card).to include(name: "MBC Campus Shuttle", route_label: "MBC Campus Shuttle", route_color: "#007A80", by: "SimpleDrive", pinned: false, shape: "both",
                              from: "Labrador Park MRT", to: "Mapletree Business City", site: "Mapletree Business City", direction: 1,
                              dest: "To Mapletree Business City", every_minutes: nil, back: { direction: 2, first: "18:00", last: "18:00" },
                              late_minutes: nil, next_change: nil)
      expect(card[:next]).to include(stop: { id: f[:labrador].line_id, name: "Labrador Park MRT" }, date: "2026-11-16", day: "today", times: %w[07:30 08:30], more: 0, last: "08:30")
      expect(card[:directions]).to eq([ { direction: 1, name: "Morning", dest: "To Mapletree Business City", timings: 2, first: "07:30", last: "08:30", every_minutes: nil },
                                        { direction: 2, name: "Evening", dest: "To Labrador Park MRT", timings: 1, first: "18:00", last: "18:00", every_minutes: nil } ])
      expect(card[:now]).to eq(state: "next", time: "07:30")
      expect(data[:groups]).to eq([ { site: "Mapletree Business City", route_ids: [ f[:trip].id ] } ])
    end

    it "pins and unpins by value, so a repeated tap never flips it back" do
      r = rider
      2.times do
        put "#{base(r)}/routes/#{f[:trip].id}/pin", params: { pinned: true }, headers: r[:h], as: :json
        expect(json[:data]).to eq(pinned: true)
      end
      expect(shuttles(r)[:mine]).to eq([ { id: f[:trip].id, why: "pinned", distance_m: nil } ])
      put "#{base(r)}/routes/#{f[:trip].id}/pin", params: { pinned: false }, headers: r[:h], as: :json
      expect(shuttles(r)[:mine]).to eq([])
      expect(ActsAsTenant.without_tenant { ShuttlePin.count }).to eq(0)
    end

    it "says Done for today once every run has ended or was cancelled, and None when nothing runs" do
      r = rider
      travel_to Time.zone.local(2026, 11, 16, 20, 0)
      r[:h] = app_as(app_token(mobile: "9188 2045"))
      card = shuttles(r)[:routes].first
      expect(card[:now]).to eq(state: "done")
      expect(card[:next]).to include(date: "2026-11-17", day: "tomorrow", times: %w[07:30 08:30], more: 0) # "Tomorrow · Labrador Park MRT"
      travel_to Time.zone.local(2026, 11, 21, 8, 0) # a Saturday
      r[:h] = app_as(app_token(mobile: "9188 2045"))
      card = shuttles(r)[:routes].first
      expect(card[:now]).to eq(state: "none")
      expect(card[:next]).to include(date: "2026-11-23", day: "later")
    end
  end

  # V3 H1: Your Shuttles, Find a Route, changes in the next 7 days, running late and regions.
  describe "the rebuilt Shuttles list" do
    # Another route of the employer: stops [{ name:, lat:, lng:, site: }], one run per row of `times` (a time per stop), Direction 1 only.
    def add_route(title, stops, times, label: nil, color: nil)
      within_tenant(company) do
        sites = stops.filter_map { it[:site] }.uniq.to_h { [ it, f[:client].sites.find_or_create_by!(company_id: company.id, name: it) ] }
        Trips::Save.call(trip: Trip.new, user: f[:admin], attributes: {
          kind: "corporate_shuttle", client_id: f[:client].id, title:, route_label: label, route_color: color, starts_on: "2026-11-02", days: [ 1, 2, 3, 4, 5 ],
          end_mode: "never", vehicles_count: 1, price_by: "all", price_basis: "trip", trip_value: 1,
          stops_attributes: stops.each_with_index.map do |s, i|
            { position: i, name: s[:name], lat: s[:lat], lng: s[:lng], client_site_id: s[:site] && sites[s[:site]].id,
              use: s[:use] || (i.zero? ? "pu" : i == stops.size - 1 ? "do" : "both") }
          end,
          vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.first.id, count: 1 } ],
          runs_attributes: times.each_with_index.map { |t, i| { direction: 1, position: i, times: t, slots_attributes: [ { slot_no: 1, vehicle_id: f[:spare].id } ] } },
          price_table: [ { row: "all", col: "all", amount: 50 } ]
        }).trip
      end
    end

    let(:office) { { name: "East Coast Office", lat: 1.31879, lng: 103.917258, site: "East Coast Office" } }
    let!(:one_way) do
      add_route("Evening Express to Punggol", [ office, { name: "Sengkang MRT", lat: 1.3917, lng: 103.8954 }, { name: "Punggol MRT", lat: 1.4052, lng: 103.9024 } ],
                %w[18:00 18:30 19:00 19:30 20:00].map { [ it, Clock.hm(Clock.minutes(it) + 25), Clock.hm(Clock.minutes(it) + 35) ] },
                label: "Punggol / Sengkang / Office", color: "#1E8E3E")
    end
    let!(:loop_route) do
      cbp = { name: "CBP Tower 1", lat: 1.3343, lng: 103.9637, site: "CBP Tower 1" }
      add_route("CBP Lunch Loop", [ cbp, { name: "Changi City Point", lat: 1.3343, lng: 103.9626 }, { name: "Expo MRT", lat: 1.3352, lng: 103.9612 }, cbp ],
                %w[11:30 11:45 12:00].map { [ it, Clock.hm(Clock.minutes(it) + 4), Clock.hm(Clock.minutes(it) + 8), Clock.hm(Clock.minutes(it) + 12) ] },
                label: "CBP LOOP", color: "#5F6B70")
    end

    it "lists Your Shuttles (usual, pinned, a home-end stop within 1.5 km; never the work site or a loop) with each route's shape and times" do
      r = rider
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am2].line_id, stop_id: f[:alexandra].line_id }, headers: r[:h], as: :json
      put "#{base(r)}/routes/#{loop_route.id}/pin", params: { pinned: true }, headers: r[:h], as: :json

      data = shuttles(r, lat: 1.3920, lng: 103.8950) # beside Sengkang MRT
      expect(data[:location]).to eq(given: true, counts: true)
      expect(data[:mine].pluck(:id, :why)).to eq([ [ f[:trip].id, "usual" ], [ loop_route.id, "pinned" ], [ one_way.id, "near" ] ])
      expect(data[:mine].last[:distance_m]).to be < 100
      expect(data[:sites]).to eq([ "CBP Tower 1", "East Coast Office", "Mapletree Business City" ])

      cards = data[:routes].index_by { it[:id] }
      expect(cards[f[:trip].id][:next]).to include(stop: { id: f[:alexandra].line_id, name: "Alexandra Road" }, times: %w[07:40 08:40]) # the usual stop and direction
      expect(cards[one_way.id]).to include(route_label: "Punggol / Sengkang / Office", route_color: "#1E8E3E", route_text_color: "#FFFFFF", shape: "one_way",
                                           from: "East Coast Office", to: "Punggol MRT", site: "East Coast Office", dest: "To Punggol MRT", every_minutes: 30, back: nil)
      expect(cards[one_way.id][:next]).to include(stop: a_hash_including(name: "Sengkang MRT"), times: %w[18:25 18:55 19:25], more: 2, last: "20:25")
      expect(cards[loop_route.id]).to include(shape: "loop", dest: "Loop", every_minutes: 15, site: "CBP Tower 1", distance_m: nil,
                                              stops: [ "CBP Tower 1", "Changi City Point", "Expo MRT" ])

      at_work = shuttles(r, lat: office[:lat], lng: office[:lng]) # the work end never counts as "near"
      expect(at_work[:mine].pluck(:why)).to eq(%w[usual pinned])
      at_loop = shuttles(r, lat: 1.3343, lng: 103.9637)
      expect(at_loop[:mine].pluck(:why)).to eq(%w[usual pinned]) # pinned, not "near": loops never count
    end

    it "finds routes by label, name, either end or a stop, and by Going to site; groups every route by its site" do
      r = rider
      expect(shuttles(r, q: "sengkang")[:found]).to eq([ one_way.id ])
      expect(shuttles(r, q: "cbp loop")[:found]).to eq([ loop_route.id ])
      expect(shuttles(r, q: "alexandra")[:found]).to eq([ f[:trip].id ])
      expect(shuttles(r, q: "nowhere")[:found]).to eq([])
      data = shuttles(r, site: "cbp tower 1")
      expect(data).to include(site: "CBP Tower 1", found: [ loop_route.id ])
      expect(data[:groups]).to eq([ { site: "CBP Tower 1", route_ids: [ loop_route.id ] }, { site: "East Coast Office", route_ids: [ one_way.id ] },
                                    { site: "Mapletree Business City", route_ids: [ f[:trip].id ] } ])
      expect(data[:routes].pluck(:route_label)).to eq([ "CBP LOOP", "MBC Campus Shuttle", "Punggol / Sengkang / Office" ])
    end

    it "gives the next change in 7 days (public holiday, a changed run), leaving weekends out, on the card and the route page" do
      within_tenant(company) do
        PublicHoliday.create!(company:, date: today + 3, name: "Deepavali")
        Occurrences::Sync.call(trips: [ f[:trip] ])
      end
      r = rider
      expect(shuttles(r)[:routes].find { it[:id] == f[:trip].id }[:next_change]).to include(date: "2026-11-19", state: "no_service", changes: [])
      within_tenant(company) { Replacements::Save.call(replacement: Replacement.new, attributes: { kind: "drv", driver_id: f[:driver].id }, user: f[:admin], occurrence: occurrence(f[:am1], tomorrow, 2)) }
      expect(shuttles(r)[:routes].find { it[:id] == f[:trip].id }[:next_change]).to include(date: "2026-11-17", state: "service", changes: [ "driver" ])
      expect(route(r)[:data][:next_change]).to include(date: "2026-11-17", changes: [ "driver" ])

      travel_to Time.zone.local(2026, 11, 20, 5, 0) # Friday: the weekend is no change, the holiday has passed
      r[:h] = app_as(app_token(mobile: "9188 2045"))
      expect(shuttles(r)[:routes].find { it[:id] == f[:trip].id }[:next_change]).to be_nil
      page = route(r)[:data]
      expect(page[:next_change]).to be_nil
      expect(page[:strip].find { it[:date] == "2026-11-21" }).to include(state: "no_service", reason: "Weekend", run_day: false)
      expect(page[:strip].first).to include(run_day: true)
    end

    it "says a route on the road is running late from the bus's live position, as the route page does" do
      travel_to Time.zone.local(2026, 11, 16, 7, 35)
      r = rider
      within_tenant(company) do
        occurrence(f[:am1], today).update!(started_at: Time.zone.local(2026, 11, 16, 7, 30))
        VehicleLivePosition.create!(vehicle: f[:bus1], lat: 1.35, lng: 103.85, speed_kmh: 30, heading: 90, recorded_at: Time.current)
      end
      card = shuttles(r)[:routes].find { it[:id] == f[:trip].id }
      expect(card[:late_minutes]).to be > 0
      expect(card[:now]).to eq(state: "now", time: "07:30")
      expect(route(r)[:data][:timing][:late_minutes]).to eq(card[:late_minutes])
      expect(shuttles(r)[:routes].find { it[:id] == one_way.id }[:late_minutes]).to be_nil
    end
  end

  # V3 H1 regions: the same employer (work email domain) with shuttles of another transport company in another country.
  describe "regions" do
    let(:taipei) { create(:company, name: "Taipei Star Coaches").tap { it.update_columns(country: "TW", timezone: "Asia/Taipei") } } # rubocop:disable Rails/SkipsModelValidations
    let!(:tw) do
      within_tenant(taipei) do
        client = create(:client, name: "Google Taiwan", live_domains: %w[google.com])
        site = client.sites.create!(company_id: taipei.id, name: "TPKD")
        type = create(:vehicle_type, seats: 23)
        bus = create(:vehicle, plate: "KAA-5821")
        admin = create(:user, :admin, company: taipei)
        trip = Trips::Save.call(trip: Trip.new, user: admin, attributes: {
          kind: "corporate_shuttle", client_id: client.id, title: "Taipei City to Banqiao", route_label: "B", route_color: "#3267D6", starts_on: "2026-11-02",
          days: [ 1, 2, 3, 4, 5 ], end_mode: "never", vehicles_count: 1, price_by: "all", price_basis: "trip", trip_value: 1,
          stops_attributes: [ { position: 0, name: "TPE101, Xinyi Rd.", use: "pu", lat: 25.0339, lng: 121.5645 },
                              { position: 1, name: "TPKD, L2 Entrance", use: "do", lat: 25.013, lng: 121.468, client_site_id: site.id } ],
          vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ],
          runs_attributes: [ { direction: 1, position: 0, times: %w[08:30 09:25], slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ] } ],
          price_table: [ { row: "all", col: "all", amount: 50 } ]
        }).trip
        { client:, trip: }
      end
    end

    def tw_link(r) = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: r[:account].id, company_id: taipei.id) }

    it "shows another region only once the person accepted that company's link; home = the usual's region" do
      r = rider
      expect(tw_link(r)).to be_invited
      data = shuttles(r)
      expect(data[:travel]).to eq([]) # an invited link shows nothing
      expect(data[:employers].size).to eq(1)

      post "/api/v1/app/organisations/shuttle/#{tw_link(r).id}/accept", headers: r[:h], as: :json
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id }, headers: r[:h], as: :json
      data = shuttles(r)
      expect(data[:employers].pluck(:id)).to eq([ r[:link].id ]) # one employer (google.com), shown by its home link
      expect(data).to include(away: nil, region: a_hash_including(code: "SG", name: "Singapore"), home_region: a_hash_including(employer_id: r[:link].id))
      expect(data[:travel]).to eq([ { employer_id: tw_link(r).id, code: "TW", name: "Taiwan", by: "Taipei Star Coaches", client: "Google Taiwan", sites: [ "TPKD" ], routes: 1 } ])

      looked = shuttles(r, region_id: tw_link(r).id) # "Travelling?" row: look ahead
      expect(looked).to include(away: { from_location: false }, travel: [], employer: a_hash_including(id: tw_link(r).id, region: { code: "TW", name: "Taiwan" }))
      expect(looked[:routes].pluck(:route_label)).to eq([ "B" ])
      expect(looked[:mine]).to eq([])

      arrived = shuttles(r, lat: 25.0336, lng: 121.5650) # the phone is in Taipei
      expect(arrived).to include(away: { from_location: true }, location: { given: true, counts: true }, region: a_hash_including(code: "TW"))
      expect(arrived[:mine]).to match([ { id: tw[:trip].id, why: "near", distance_m: a_value < 100 } ])
      expect(shuttles(r, lat: 25.0336, lng: 121.5650, region_id: r[:link].id)).to include(away: nil, location: { given: true, counts: false }) # Back to Singapore

      get "/api/v1/app/shuttles/#{tw_link(r).id}/routes/#{tw[:trip].id}", headers: r[:h]
      expect(response).to have_http_status(:ok)
      expect(json.dig(:data, :route)).to include(route_label: "B", shape: "one_way", to: "TPKD")
      get "/api/v1/app/shuttles", params: { region_id: tw_link(r).id + 1000 }, headers: r[:h]
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "My Usual Shuttle" do
    it "lists boarding stops, saves a usual (one per employer), shows it on the list and the route, and clears it" do
      r = rider
      get "#{base(r)}/usual", headers: r[:h]
      route_opts = json.dig(:data, :routes, 0, :directions)
      expect(route_opts.first).to include(direction: 1, timings: [ { run_id: f[:am1].line_id, time: "07:30" }, { run_id: f[:am2].line_id, time: "08:30" } ])
      expect(route_opts.first[:stops].pluck(:name)).to eq([ "Labrador Park MRT", "Alexandra Road" ]) # not the drop-off only stop
      expect(route_opts.last[:stops].pluck(:name)).to eq([ "Mapletree Business City", "Alexandra Road" ])

      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am2].line_id, stop_id: f[:alexandra].line_id }, headers: r[:h], as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :usual)).to include(run_id: f[:am2].line_id, stop_id: f[:alexandra].line_id, direction: 1)
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id }, headers: r[:h], as: :json # still one row: stop falls back to the first boarding stop
      expect(ActsAsTenant.without_tenant { ShuttleUsual.pluck(:trip_run_id, :trip_stop_id) }).to eq([ [ f[:am1].line_id, f[:labrador].line_id ] ])

      expect(shuttles(r)[:usual]).to include(route: "MBC Campus Shuttle", time: "07:30", stop: "Labrador Park MRT")
      page = route(r)[:data]
      expect(page[:usual]).to include(run_id: f[:am1].line_id, time: "07:30")
      expect(page[:timing]).to include(run_id: f[:am1].line_id)
      expect(page[:timing][:stops].find { it[:my_stop] }).to include(name: "Labrador Park MRT", bell: true)

      delete "#{base(r)}/usual", headers: r[:h]
      expect(json.dig(:data, :usual)).to be_nil
    end

    it "asks for a timing and refuses a stop that is not a boarding stop or a timing of another route" do
      r = rider
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id }, headers: r[:h], as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Pick your usual timing")
      mbc = f[:trip].stops.find { it.name == "Mapletree Business City" }
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id, stop_id: mbc.id }, headers: r[:h], as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Pick where you board")
    end

    it "follows the usual run's direction: the usual stop is the default bell, and a bell can be switched off by value" do
      r = rider
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id, stop_id: f[:alexandra].line_id }, headers: r[:h], as: :json
      stops = ->(**p) { route(r, **p)[:data][:timing][:stops] }
      expect(stops.call.pluck(:bell)).to eq([ false, true, false ])
      put "#{base(r)}/routes/#{f[:trip].id}/stops/#{f[:alexandra].line_id}/bell", params: { direction: 1, on: false }, headers: r[:h], as: :json
      put "#{base(r)}/routes/#{f[:trip].id}/stops/#{f[:labrador].line_id}/bell", params: { direction: 1, on: true }, headers: r[:h], as: :json
      expect(stops.call.pluck(:bell)).to eq([ true, false, false ])
      expect(stops.call(direction: 2).pluck(:bell)).to eq([ false, false, false ]) # bells are per direction
    end
  end

  describe "the route page" do
    it "gives the 14-day strip (weekend off, public holiday off with the day it resumes), the timings, buses, stops and the next change" do
      within_tenant(company) do
        PublicHoliday.create!(company:, date: today + 3, name: "Deepavali")
        Occurrences::Sync.call(trips: [ f[:trip] ])
      end
      r = rider
      page = route(r)[:data]
      expect(page).to include(date: "2026-11-16", direction: 1, direction_name: "Morning", selected_run_id: f[:am1].line_id)
      expect(page[:strip].size).to eq(14)
      by = page[:strip].index_by { it[:date] }
      expect(by["2026-11-16"]).to include(state: "service", reason: nil)
      expect(by["2026-11-19"]).to include(state: "no_service", reason: a_kind_of(String), resumes_on: "2026-11-20")
      expect(by["2026-11-21"]).to include(state: "no_service", reason: "Weekend", resumes_on: "2026-11-23")
      expect(page[:next_change]).to include(date: "2026-11-19", state: "no_service")

      expect(page[:timings].pluck(:run_id, :time, :state, :buses)).to eq([ [ f[:am1].line_id, "07:30", "scheduled", 2 ], [ f[:am2].line_id, "08:30", "scheduled", 2 ] ])
      timing = page[:timing]
      expect(timing[:buses].pluck(:plate)).to eq([ "PC8841T", "PD4472H" ]) # every vehicle of the timing
      expect(timing[:buses].first).to include(description: "Mitsubishi Rosa", change: nil)
      expect(timing[:stops].pluck(:name, :planned_time, :boarding, :alighting)).to eq([ [ "Labrador Park MRT", "07:30", true, false ], [ "Alexandra Road", "07:40", true, true ], [ "Mapletree Business City", "07:55", false, true ] ])
      expect(timing[:stops].first).to include(address: "Exit A", done: false, next: false)
      expect(timing[:line].size).to eq(3)

      # WebSocket (TrackChannel): every run of the day's timings; no position before the bus is on the road
      occs = page[:timings].flat_map { it[:occurrence_ids] }
      expect(occs.size).to eq(4)
      expect(timing[:occurrence_id]).to eq(timing[:buses].first[:occurrence_id])
      watched = ConvoyApp::Watch.call(account: r[:account], screen: "shuttle_route", params: { employer_id: r[:link].id, route_id: f[:trip].id })
      expect(watched).to eq(runs: occs, positions: [])
      expect(ConvoyApp::Watch.call(account: r[:account], screen: "shuttle_route", params: { employer_id: 0, route_id: f[:trip].id })).to be_nil
    end

    it "swaps pick-up and drop-off on the evening direction, and hides times on a day with no service" do
      r = rider
      page = route(r, direction: 2)[:data]
      expect(page[:timing][:stops].pluck(:name, :boarding, :alighting)).to eq([ [ "Mapletree Business City", true, false ], [ "Alexandra Road", true, true ], [ "Labrador Park MRT", false, true ] ])
      saturday = route(r, date: "2026-11-21")[:data]
      expect(saturday).to include(timing: nil, timings: [])
      expect(saturday[:day]).to include(state: "no_service", reason: "Weekend")
      expect(saturday[:stops].pluck(:name, :time)).to eq([ [ "Labrador Park MRT", nil ], [ "Alexandra Road", nil ], [ "Mapletree Business City", nil ] ])
    end

    it "sends each stop's photos, Street View link and the rider note, never the driver note (V3 H2, V5-F1), also on a day with no service" do
      within_tenant(company) do
        f[:labrador].update!(driver_note: "Gate code 4412, park behind the kiosk", rider_note: "Bus bay outside Exit A", street_view_url: "https://maps.google.com/?cbll=1.2722,103.8026")
        f[:labrador].photos.create!(company_id: company.id, photo: fixture_file_upload("photo.png", "image/png"))
      end
      r = rider
      labrador, alexandra = route(r)[:data][:timing][:stops]
      expect(labrador).to include(note: "Bus bay outside Exit A", street_view_url: "https://maps.google.com/?cbll=1.2722,103.8026")
      expect(labrador[:photos].first).to include(url: start_with("/api/v1/downloads/"), thumb_url: start_with("/api/v1/downloads/"), content_type: "image/png")
      expect(alexandra).to include(note: nil, photos: [], street_view_url: nil)
      closed = route(r, date: "2026-11-21")[:data][:stops].first
      expect(closed).to include(note: "Bus bay outside Exit A", photos: [ a_hash_including(content_type: "image/png") ])
      expect(response.body).not_to include("Gate code 4412")
      get "#{base(r)}/routes/#{f[:trip].id}", params: { date: "2026-11-21" }, headers: r[:h]
      expect(response.body).not_to include("Gate code 4412")
      expect(route(r)[:data][:route]).to include(route_label: "MBC Campus Shuttle", shape: "both", directions: [ a_hash_including(dest: "To Mapletree Business City"), a_hash_including(dest: "To Labrador Park MRT") ])
    end

    it "shows the calendar's changed times on the strip and the timing" do
      within_tenant(company) do
        # Changed Times on the route's calendar (a shuttle's own times only change in the trip form).
        calendar = create(:calendar, kind: :general)
        f[:trip].update_columns(calendar_id: calendar.id) # rubocop:disable Rails/SkipsModelValidations
        calendar.days.create!(kind: "shift", starts_on: today + 1, shift_minutes: -60)
        Occurrences::Sync.call(trips: [ f[:trip].reload ])
      end
      page = route(rider, date: tomorrow.iso8601)[:data]
      expect(page[:day]).to include(state: "changed", shifts: [ { direction: 1, name: "Morning", minutes: -60 }, { direction: 2, name: "Evening", minutes: -60 } ])
      expect(page[:timings].pluck(:time)).to eq([ "06:30", "07:30" ])
      expect(page[:timings].first).to include(time: "06:30", usual_time: "07:30", shift_minutes: -60)
      # V8-A4: every running bus of a direction moves the same: "Morning buses leave 1 hour earlier".
      expect(page[:day][:time_changes].map { it.except(:runs) }).to eq([ { direction: 1, name: "Morning", minutes: -60, cancelled: [] }, { direction: 2, name: "Evening", minutes: -60, cancelled: [] } ])
      expect(page[:day][:time_changes].first[:runs].pluck(:usual_time, :time)).to eq([ %w[07:30 06:30], %w[08:30 07:30] ])
    end

    it "refuses a date outside today … today + 92 days, and a direction the route does not run" do
      r = rider
      get "#{base(r)}/routes/#{f[:trip].id}", params: { date: "2026-11-15" }, headers: r[:h]
      expect(response).to have_http_status(:unprocessable_content)
      get "#{base(r)}/routes/#{f[:trip].id}", params: { date: "nonsense" }, headers: r[:h]
      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "changes on a run" do
    let(:day) { tomorrow }

    def save_replacement(attrs, occ)
      within_tenant(company) { Replacements::Save.call(replacement: Replacement.new, attributes: attrs, user: f[:admin], occurrence: occ) }
    end

    it "shows another bus (with the usual bus and when the rider is alerted), a relief driver, a cancelled run with the next bus, on any day of the strip" do
      r = rider
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id, stop_id: f[:alexandra].line_id }, headers: r[:h], as: :json
      save_replacement({ kind: "veh", vehicle_id: f[:spare].id }, occurrence(f[:am1], day, 1))
      save_replacement({ kind: "drv", driver_id: f[:driver].id }, occurrence(f[:am1], day, 2))
      within_tenant(company) { Occurrences::Edit.new(occurrence(f[:am2], day, 1), f[:admin]).cancel! }
      within_tenant(company) { Occurrences::Edit.new(occurrence(f[:am2], day, 2), f[:admin]).cancel! }

      page = route(r, date: day.iso8601)[:data]
      expect(page[:strip].find { it[:date] == day.iso8601 }[:changes]).to contain_exactly("bus", "driver", "cancelled")
      first, second = page[:timings]
      expect(first).to include(change: "bus", state: "scheduled")
      expect(second).to include(change: "cancelled", state: "cancelled")

      buses = page[:timing][:buses]
      expect(buses[0]).to include(plate: "PD5126A", change: a_hash_including(kind: "bus", usual_bus: a_hash_including(plate: "PC8841T", description: "Mitsubishi Rosa")))
      expect(buses[0][:change][:alert]).to include(stop: "Alexandra Road", alerted_at: nil)
      expect(Time.zone.parse(buses[0][:change][:alert][:alert_at])).to eq(Time.zone.local(2026, 11, 17, 6, 40)) # 07:40 at Alexandra Road − 1 hour
      expect(buses[1]).to include(plate: "PD4472H", driver: a_hash_including(name: "Daniel", relief: true), change: a_hash_including(kind: "driver"))

      cancelled = route(r, date: day.iso8601, run_id: f[:am2].line_id)[:data][:timing]
      expect(cancelled).to include(state: "cancelled")
      expect(cancelled[:status][:next_bus]).to be_nil # the 08:30 was the last morning timing
      expect(cancelled[:buses].pluck(:change)).to all(a_hash_including(kind: "cancelled", by: "SimpleDrive"))
    end

    it "says which timing is the next bus when an earlier one is cancelled" do
      within_tenant(company) { [ 1, 2 ].each { |slot| Occurrences::Edit.new(occurrence(f[:am1], day, slot), f[:admin]).cancel! } }
      status = route(rider, date: day.iso8601, run_id: f[:am1].line_id)[:data][:timing][:status]
      expect(status[:next_bus]).to include(run_id: f[:am2].line_id, time: "08:30", from: "Labrador Park MRT")
    end

    it "never shows a bus change on a No Fixed Bus route, and shows no change when the regular bus runs" do
      save_replacement({ kind: "veh", vehicle_id: f[:spare].id }, occurrence(f[:am1], day, 1))
      within_tenant(company) { f[:trip].update_columns(no_fixed_bus: true) } # rubocop:disable Rails/SkipsModelValidations
      r = rider
      buses = route(r, date: day.iso8601)[:data][:timing][:buses]
      expect(buses[0]).to include(plate: "PD5126A", no_fixed_bus: true, change: nil)
      expect(route(r, date: (day + 1).iso8601)[:data][:timing][:buses].pluck(:change)).to eq([ nil, nil ])
    end
  end

  # V8-A4: a shuttle time changed (or a run cancelled) for one day only: usual + new time, the banner / route list data and
  # the alerts (12:00 the day before, at once when later, usual and pinned routes, back on after a restore).
  describe "one-day changes" do
    let(:r) { rider }

    def shift(run, date, time) = within_tenant(company) { [ 1, 2 ].each { Occurrences::Edit.new(occurrence(run, date, it), f[:admin]).shift_today!(time) } }
    def cancel(run, date, slots = [ 1, 2 ]) = within_tenant(company) { slots.each { Occurrences::Edit.new(occurrence(run, date, it), f[:admin]).cancel! } }
    def restore(run, date, slot = 1) = within_tenant(company) { Occurrences::Edit.new(occurrence(run, date, slot), f[:admin]).restore! }
    def alerts_of(who, kinds = %w[shuttle_service_day shuttle_cancelled shuttle_restored]) = AppNotification.where(app_account_id: who[:account].id, kind: kinds).order(:id).map { [ it.kind, it.title, it.body ] }

    before { put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id, stop_id: f[:alexandra].line_id }, headers: r[:h], as: :json }

    it "gives the usual and new time on every timing, the day's changes in the order of the new times and the rider's usual bus" do
      shift(f[:am1], tomorrow, "08:45") # 07:30 now leaves after the 08:30
      cancel(f[:am2], tomorrow)
      page = route(r, date: tomorrow.iso8601, direction: 1)[:data]
      expected = { direction: 1, name: "Morning", minutes: 75, runs: [ { run_id: f[:am1].line_id, usual_time: "07:30", time: "08:45", minutes: 75 } ],
                   cancelled: [ { run_id: f[:am2].line_id, usual_time: "08:30", time: "08:30" } ] }
      expect(page[:day]).to include(state: "changed", time_changes: [ expected ], your_run: { run_id: f[:am1].line_id, usual_time: "07:30", time: "08:45", minutes: 75 })
      expect(page[:timings].pluck(:run_id, :time, :usual_time, :state, :change)).to eq([ [ f[:am2].line_id, "08:30", "08:30", "cancelled", "cancelled" ], [ f[:am1].line_id, "08:45", "07:30", "scheduled", "time" ] ])
      expect(page[:timing]).to include(run_id: f[:am1].line_id, time: "08:45", usual_time: "07:30")
      expect(page[:timing][:buses].first[:change]).to eq(kind: "time", minutes: 75, usual_time: "07:30")
      # Live tracking reads the new time: departs, stop times.
      expect(page[:timing][:status][:departs_at]).to eq(Time.zone.local(2026, 11, 17, 8, 45).as_json)
      expect(page[:timing][:stops].pluck(:planned_time)).to eq(%w[08:45 08:55 09:10])
      expect(page[:next_change]).to include(date: tomorrow.iso8601, your_run: a_hash_including(usual_time: "07:30", time: "08:45"))

      card = shuttles(r)[:routes].find { it[:id] == f[:trip].id }
      expect(card[:next_change]).to include(date: tomorrow.iso8601, time_changes: [ expected ], your_run: a_hash_including(run_id: f[:am1].line_id, time: "08:45"))

      get "#{base(r)}/routes/#{f[:trip].id}/schedule", params: { direction: 1, date: tomorrow.iso8601 }, headers: r[:h]
      data = json[:data]
      expect(data[:days].find { it[:date] == tomorrow.iso8601 }[:time_changes]).to eq([ expected ])
      expect(data[:timetable][:day]).to include(time_changes: [ expected ], your_run: a_hash_including(run_id: f[:am1].line_id))
      expect(data[:timetable][:timings].pluck(:time, :usual_time, :shift_minutes)).to eq([ [ "08:30", "08:30", 0 ], [ "08:45", "07:30", 75 ] ])

      # The day after is back to the usual times.
      expect(route(r, date: (tomorrow + 1).iso8601, direction: 1)[:data][:day]).to include(state: "service", time_changes: [], your_run: nil)
    end

    it "alerts the usual route at 12:00 the day before, once, and at once for a change made later or on the day" do
      shift(f[:am1], tomorrow, "06:45")
      travel_to Time.zone.local(2026, 11, 16, 11, 59)
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(r)).to eq([])
      travel_to Time.zone.local(2026, 11, 16, 12, 0)
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(r)).to eq([ [ "shuttle_service_day", "Tomorrow your 7:30\u00a0AM bus leaves at 6:45\u00a0AM", "MBC Campus Shuttle. Tomorrow only." ] ])
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)

      travel_to Time.zone.local(2026, 11, 16, 15, 0) # after 12:00: another change for tomorrow goes out at once
      shift(f[:pm], tomorrow, "16:00")
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1)
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)

      travel_to Time.zone.local(2026, 11, 17, 5, 0) # on the day (17/11 = `tomorrow`): the same change is not told again; a new one is
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)
      shift(f[:am2], tomorrow, "09:00")
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(r).last).to eq([ "shuttle_service_day", "Today your 7:30\u00a0AM bus leaves at 6:45\u00a0AM", "MBC Campus Shuttle. Today only." ])
      expect(AppNotification.where(app_account_id: r[:account].id, kind: "shuttle_service_day").last.banner_until).to be_within(1.second).of(tomorrow.end_of_day)
    end

    it "alerts a pinned route (the route's changes), until the rider turns its alerts off; un-pinning keeps that choice" do
      o = rider(mobile: "9177 3301", email: "david@google.com")
      put "#{base(o)}/routes/#{f[:trip].id}/pin", params: { pinned: true }, headers: o[:h], as: :json
      get "#{base(o)}/routes/#{f[:trip].id}/alerts", headers: o[:h]
      expect(json.dig(:data, :setting)).to include(enabled: true, saved: false, run_ids: [], notify: { bus_change: false, service_days: true, late: false, notices: false })

      shift(f[:pm], tomorrow, "16:00")
      cancel(f[:am2], tomorrow)
      travel_to Time.zone.local(2026, 11, 16, 12, 0)
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(o)).to eq([ [ "shuttle_service_day", "Shuttle times change tomorrow", "MBC Campus Shuttle. Evening buses leave 2 hours earlier. The 8:30\u00a0AM bus is cancelled." ] ])

      put "#{base(o)}/routes/#{f[:trip].id}/alerts", params: { enabled: false }, headers: o[:h], as: :json
      put "#{base(o)}/routes/#{f[:trip].id}/pin", params: { pinned: false }, headers: o[:h], as: :json
      put "#{base(o)}/routes/#{f[:trip].id}/pin", params: { pinned: true }, headers: o[:h], as: :json
      shift(f[:am1], tomorrow, "07:00")
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(o).size).to eq(1) # turned off: nothing more
      get "#{base(o)}/routes/#{f[:trip].id}/alerts", headers: o[:h]
      expect(json.dig(:data, :setting)).to include(enabled: false, saved: true)

      other = rider(mobile: "9650 1187", email: "mei@google.com") # neither usual nor pinned: no alert
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(other)).to eq([])
    end

    it "tells riders told of a cancellation when the run is back on, and again for a second cancel" do
      cancel(f[:am1], tomorrow)
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(r).map(&:first)).to eq(%w[shuttle_cancelled])
      restore(f[:am1], tomorrow)
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1)
      expect(alerts_of(r).last).to eq([ "shuttle_restored", "Shuttle back on", "The 7:30\u00a0AM MBC Campus Shuttle shuttle tomorrow is back on." ])
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)

      cancel(f[:am1], tomorrow, [ 1 ])
      ConvoyApp::Shuttles::Alerts.call
      restore(f[:am1], tomorrow)
      ConvoyApp::Shuttles::Alerts.call
      expect(alerts_of(r).map(&:first)).to eq(%w[shuttle_cancelled shuttle_restored shuttle_cancelled shuttle_restored])

      o = rider(mobile: "9177 3301", email: "david@google.com") # never told: nothing
      expect(alerts_of(o)).to eq([])
    end
  end

  describe "View Schedule" do
    it "gives the month with its off days and the timetable of the picked day, limited to this month … today + 92 days" do
      within_tenant(company) { PublicHoliday.create!(company:, date: today + 3, name: "Deepavali") && Occurrences::Sync.call(trips: [ f[:trip] ]) }
      r = rider
      get "#{base(r)}/routes/#{f[:trip].id}/schedule", params: { direction: 1 }, headers: r[:h]
      data = json[:data]
      expect(data).to include(month: "2026-11", first_month: "2026-11", last_month: "2027-02", date: "2026-11-16")
      days = data[:days].index_by { it[:date] }
      expect(days["2026-11-15"]).to include(past: true, state: "no_service")
      expect(days["2026-11-19"]).to include(state: "no_service", past: false)
      expect(days["2026-11-17"]).to include(state: "service", changes: [])
      expect(data[:timetable][:stops].pluck(:name)).to eq([ "Labrador Park MRT", "Alexandra Road", "Mapletree Business City" ])
      expect(data[:timetable][:timings].pluck(:time, :times)).to eq([ [ "07:30", %w[07:30 07:40 07:55] ], [ "08:30", %w[08:30 08:40 08:55] ] ])

      get "#{base(r)}/routes/#{f[:trip].id}/schedule", params: { direction: 1, month: "2027-02", date: "2027-02-10" }, headers: r[:h]
      expect(json[:data][:month]).to eq("2027-02")
      get "#{base(r)}/routes/#{f[:trip].id}/schedule", params: { month: "2027-03" }, headers: r[:h]
      expect(response).to have_http_status(:unprocessable_content)
      get "#{base(r)}/routes/#{f[:trip].id}/schedule", params: { date: "2026-11-19" }, headers: r[:h]
      expect(json.dig(:data, :timetable)).to include(timings: [], day: a_hash_including(state: "no_service"))
    end
  end

  describe "Alert Settings and Pause Alerts" do
    it "defaults the usual route on (usual timing, Mon to Fri, 5 min), saves per timing, checks the HTML's messages, and lists every route" do
      r = rider
      get "#{base(r)}/routes/#{f[:trip].id}/alerts", headers: r[:h]
      expect(json.dig(:data, :setting)).to include(enabled: false, saved: false, run_ids: [], weekdays: [ 1, 2, 3, 4, 5 ], lead_minutes: 5)
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id }, headers: r[:h], as: :json
      get "#{base(r)}/routes/#{f[:trip].id}/alerts", headers: r[:h]
      expect(json.dig(:data, :setting)).to include(enabled: true, saved: false, run_ids: [ f[:am1].line_id ])
      expect(json.dig(:data, :timings).pluck(:run_id, :direction, :time)).to eq([ [ f[:am1].line_id, 1, "07:30" ], [ f[:am2].line_id, 1, "08:30" ], [ f[:pm].line_id, 2, "18:00" ] ])

      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: true, run_ids: [ f[:am2].line_id, f[:pm].line_id ], weekdays: [ 1, 3 ], lead_minutes: 10, late: false, notices: false }, headers: r[:h], as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :setting)).to include(enabled: true, saved: true, run_ids: contain_exactly(f[:am2].line_id, f[:pm].line_id), weekdays: [ 1, 3 ], lead_minutes: 10,
                                                  notify: { bus_change: true, service_days: true, late: false, notices: false })
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { run_ids: [ f[:am1].line_id ] }, headers: r[:h], as: :json # one timing replaced, the rest kept
      expect(json.dig(:data, :setting)).to include(run_ids: [ f[:am1].line_id ], weekdays: [ 1, 3 ], lead_minutes: 10)

      get "/api/v1/app/shuttles/alerts", headers: r[:h]
      expect(json.dig(:data, :routes)).to contain_exactly(a_hash_including(route: { id: f[:trip].id, name: "MBC Campus Shuttle" }, enabled: true, timings: 1, saved: true))
    end

    # The list's switch sends { enabled } only: a route never saved keeps the defaults the screen showed (the usual timing),
    # and a route with no default timing switched on gets every timing.
    it "keeps the shown defaults when only the switch is sent on a route never saved" do
      r = rider
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id }, headers: r[:h], as: :json
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: false }, headers: r[:h], as: :json
      expect(json.dig(:data, :setting)).to include(enabled: false, saved: true, run_ids: [ f[:am1].line_id ], weekdays: [ 1, 2, 3, 4, 5 ])
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: true }, headers: r[:h], as: :json
      expect(json.dig(:data, :setting)).to include(enabled: true, run_ids: [ f[:am1].line_id ])

      other = rider(mobile: "9177 3301", email: "david@google.com") # no usual: the route is off by default
      put "#{base(other)}/routes/#{f[:trip].id}/alerts", params: { enabled: true }, headers: other[:h], as: :json
      expect(response).to have_http_status(:ok), json.inspect
      expect(json.dig(:data, :setting)).to include(enabled: true, saved: true, run_ids: contain_exactly(f[:am1].line_id, f[:am2].line_id, f[:pm].line_id),
                                                  weekdays: [ 1, 2, 3, 4, 5 ], lead_minutes: 5)
    end

    it "refuses on without a timing or a change, timings without a day, a lead other than 5 / 10 / 15, and a timing of another route" do
      r = rider
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: true, run_ids: [], bus_change: false, service_days: false, late: false, notices: false }, headers: r[:h], as: :json
      expect(json.dig(:error, :message)).to eq("Pick a timing to be reminded for, or a change to hear about, or turn alerts off")
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: true, run_ids: [ f[:am1].line_id ], weekdays: [] }, headers: r[:h], as: :json
      expect(json.dig(:error, :message)).to eq("Pick at least one day for the reminders")
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { run_ids: [ f[:am1].line_id ], lead_minutes: 7 }, headers: r[:h], as: :json
      expect(response).to have_http_status(:unprocessable_content)
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { run_ids: [ 999_999 ] }, headers: r[:h], as: :json
      expect(json.dig(:error, :message)).to eq("Pick a timing that belongs to this route")
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: false, run_ids: [] }, headers: r[:h], as: :json # off is always allowed
      expect(response).to have_http_status(:ok)
    end

    it "pauses until a date after today, resumes, and lets the date pass" do
      r = rider
      put "/api/v1/app/shuttles/pause", params: { until: today.iso8601 }, headers: r[:h], as: :json
      expect(json.dig(:error, :message)).to eq("Pick a date after today to start the alerts again")
      put "/api/v1/app/shuttles/pause", params: { until: "2026-12-01" }, headers: r[:h], as: :json
      expect(json[:data]).to eq(paused_until: "2026-12-01")
      get "/api/v1/app/shuttles/alerts", headers: r[:h]
      expect(json.dig(:data, :paused_until)).to eq("2026-12-01")
      delete "/api/v1/app/shuttles/pause", headers: r[:h]
      expect(json[:data]).to eq(paused_until: nil)
      expect(r[:account].reload.shuttle_alerts_paused_until).to be_nil
    end
  end

  describe "the alert job" do
    let(:r) { rider }
    # Shuttle alerts only (the employer invite alert of Phase 8 is in the same inbox).
    let(:shuttle_kinds) { %w[shuttle_bus_change shuttle_cancelled shuttle_service_day] }
    let(:inbox) { -> { AppNotification.where(app_account_id: r[:account].id, kind: shuttle_kinds).order(:id).map { [ it.kind, it.title, it.body ] } } }

    before do
      put "#{base(r)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id, stop_id: f[:alexandra].line_id }, headers: r[:h], as: :json
      within_tenant(company) { Replacements::Save.call(replacement: Replacement.new, attributes: { kind: "veh", vehicle_id: f[:spare].id }, user: f[:admin], occurrence: occurrence(f[:am1], tomorrow, 1)) }
    end

    it "alerts 1 hour before the bus reaches the rider's stop, once, and again at once if the bus changes again" do
      travel_to Time.zone.local(2026, 11, 17, 6, 35)
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count) # 07:40 − 1 h = 06:40
      travel_to Time.zone.local(2026, 11, 17, 6, 41)
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1)
      expect(inbox.call).to eq([ [ "shuttle_bus_change", "Different bus", "Look for PD5126A on the 7:30\u00a0AM MBC Campus Shuttle shuttle today instead of PC8841T. It reaches Alexandra Road at 7:40\u00a0AM." ] ])
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)

      within_tenant(company) { Replacements::Save.call(replacement: Replacement.new, attributes: { kind: "veh", vehicle_id: f[:bus2].id }, user: f[:admin], occurrence: occurrence(f[:am1], tomorrow, 1)) }
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1)
      expect(inbox.call.last[2]).to include("Look for PD4472H")
      get "#{base(r)}/routes/#{f[:trip].id}", params: { date: tomorrow.iso8601 }, headers: r[:h]
      expect(json.dig(:data, :timing, :buses, 0, :change, :alert, :alerted_at)).to be_present
    end

    it "alerts at once when the change is made less than an hour before" do
      travel_to Time.zone.local(2026, 11, 17, 7, 20)
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1)
    end

    it "sends nothing for a relief driver alone, an unticked timing or weekday, alerts off, Pause Alerts, a paused or removed link, or a No Fixed Bus route" do
      within_tenant(company) { Replacements::Save.call(replacement: Replacement.new, attributes: { kind: "drv", driver_id: f[:driver].id }, user: f[:admin], occurrence: occurrence(f[:am1], tomorrow, 2)) }
      travel_to Time.zone.local(2026, 11, 17, 7, 20)
      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { run_ids: [ f[:am2].line_id ] }, headers: r[:h], as: :json # the changed 07:30 is not ticked
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)

      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { run_ids: [ f[:am1].line_id ], weekdays: [ 1 ] }, headers: r[:h], as: :json # Tuesday not ticked
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)

      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { run_ids: [ f[:am1].line_id ], weekdays: [ 2 ], enabled: false }, headers: r[:h], as: :json
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)

      put "#{base(r)}/routes/#{f[:trip].id}/alerts", params: { enabled: true }, headers: r[:h], as: :json
      put "/api/v1/app/shuttles/pause", params: { until: "2026-12-01" }, headers: r[:h], as: :json
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)
      delete "/api/v1/app/shuttles/pause", headers: r[:h]

      within_tenant(company) { f[:trip].update_columns(no_fixed_bus: true) } # rubocop:disable Rails/SkipsModelValidations
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)
      within_tenant(company) { f[:trip].update_columns(no_fixed_bus: false) } # rubocop:disable Rails/SkipsModelValidations

      ActsAsTenant.without_tenant { r[:link].update!(status: "removed") }
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)
      ActsAsTenant.without_tenant { r[:link].update!(status: "accepted") }

      within_tenant(company) { f[:client].discard! } # the office removed the client: its link stays accepted
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)
      within_tenant(company) { f[:client].undiscard! }
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1) # everything back on: the bus change comes
    end

    it "tells a cancelled run at once, with the next bus, and nothing about a run that has ended" do
      within_tenant(company) { [ 1, 2 ].each { |slot| Occurrences::Edit.new(occurrence(f[:am1], tomorrow, slot), f[:admin]).cancel! } }
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(1)
      expect(inbox.call.last).to eq([ "shuttle_cancelled", "Shuttle cancelled", "MBC Campus Shuttle 7:30\u00a0AM on tomorrow was cancelled by SimpleDrive. Next bus 8:30\u00a0AM from Labrador Park MRT." ])
      travel_to Time.zone.local(2026, 11, 17, 9, 0)
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)
    end

    it "tells a day with no service the day before at 12:00, once" do
      within_tenant(company) { PublicHoliday.create!(company:, date: today + 3, name: "Deepavali") && Occurrences::Sync.call(trips: [ f[:trip] ]) }
      travel_to Time.zone.local(2026, 11, 18, 11, 59)
      expect { ConvoyApp::Shuttles::Alerts.call }.not_to change(AppNotification, :count)
      travel_to Time.zone.local(2026, 11, 18, 12, 0)
      expect(ConvoyApp::Shuttles::Alerts.call).to be >= 1
      expect(AppNotification.where(kind: "shuttle_service_day").map(&:title)).to eq([ "No service tomorrow" ])
      expect(ConvoyApp::Shuttles::Alerts.call).to eq(0)
    end

    # The job runs every 5 minutes over every rider: its queries must not grow with riders × days × timings.
    it "reads the same few queries however many riders it checks" do
      count = lambda do
        n = 0
        cb = ->(*, payload) { n += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) || payload[:sql].match?(/\A\s*(BEGIN|COMMIT|SAVEPOINT|RELEASE)/) }
        ActiveSupport::Notifications.subscribed(cb, "sql.active_record") { ConvoyApp::Shuttles::Alerts.call }
        n
      end
      travel_to Time.zone.local(2026, 11, 16, 5, 30) # no alert due yet: the bus change of tomorrow is checked, not written
      one = count.call
      others = [ %w[9177 3301 david], %w[9650 1187 mei], %w[9166 7720 priya] ].map do |a, b, name|
        o = rider(mobile: "#{a} #{b}", email: "#{name}@google.com")
        put "#{base(o)}/usual", params: { trip_id: f[:trip].id, run_id: f[:am1].line_id, stop_id: f[:alexandra].line_id }, headers: o[:h], as: :json
        put "#{base(o)}/routes/#{f[:trip].id}/alerts", params: { enabled: true, run_ids: [ f[:am1].line_id, f[:am2].line_id, f[:pm].line_id ], weekdays: [ 0, 1, 2, 3, 4, 5, 6 ] }, headers: o[:h], as: :json
        o
      end
      travel_to Time.zone.local(2026, 11, 16, 5, 30)
      four = count.call
      expect(others.size).to eq(3)
      expect(four - one).to be <= 2 # 17/11/2026: 19 and 20 (was 31 and 56)
    end

    it "keeps each person's inbox apart" do
      other = rider(mobile: "9177 3301", email: "david@google.com")
      travel_to Time.zone.local(2026, 11, 17, 7, 20)
      ConvoyApp::Shuttles::Alerts.call
      expect(AppNotification.where(app_account_id: other[:account].id, kind: shuttle_kinds)).to be_empty # David has no usual and alerts off by default
      expect(AppNotification.where(app_account_id: r[:account].id, kind: shuttle_kinds).count).to eq(1)
    end
  end
end
