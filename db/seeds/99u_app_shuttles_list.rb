# Convoy App Shuttles list rebuilt (V3 H1, changes/2026-12-01-app-shuttles-list.md) and the stop picture (H2, 2026-12-07):
# the prototype's sample routes for Google, as real Corporate Shuttle trips.
# - Singapore (SimpleDrive · Google Asia Pacific): F (MBC Campus Shuttle, 41_shuttles), ECO CBP (both ways, No Fixed Bus),
#   N (both ways, every 15 min), WEN LS (both ways, every 20 min), Punggol / Sengkang / Office (one way, evenings) and CBP LOOP
#   (Direction 1 ends where it starts). Sites East Coast Office, CBP Tower 1 and WEN, so "Going to" has 2+ chips. Every stop
#   has the description drivers and riders see; a few have a Street View link and a sample photo (H2).
# - Taiwan (Taipei Star Coaches, a second transport company; TW is not open yet, so the company is saved without the country
#   check, seed only): Google Taiwan with google.com Live under Staff Access, routes B, R (one way) and Y to TPKD.
# Rachel Tan (rachel.tan@google.com, 99a / 99c / 99f) accepts the Taiwan link, so her list shows "Travelling? Taiwan · TPKD"; her
# usual (F, Singapore) keeps Singapore as the home region; a phone in Taipei (lat 25.0336, lng 121.5650) switches to Taiwan.
# Idempotent: routes found by label, the company by code, vehicles by plate, the link accepted once.
minutes = ->(hm) { Clock.minutes(hm) }
hm = ->(m) { Clock.hm(m) }
# Runs every `every` minutes from `first` to `last`, each with a time per stop (`offsets` minutes after the start).
runs_for = lambda do |direction, first, last, every, offsets, vehicle_id|
  (minutes.(first)..minutes.(last)).step(every).each_with_index.map do |start, i|
    { direction:, position: i, times: offsets.map { hm.(start + it) }, slots_attributes: [ { slot_no: 1, vehicle_id: } ] }
  end
end
street_view = ->(lat, lng) { "https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=#{lat},#{lng}" }

with_company("SD") do
  Time.use_zone(ActsAsTenant.current_tenant.timezone) do
    admin = User.find_by!(email: "ops@simpledrive.sg")
    google = Client.kept.find_by!(name: "Google Asia Pacific")
    calendar = Calendar.kept.find_by(name: "Google Office Calendar")
    east = VehicleTeam.find_by(name: "East")
    site = lambda do |name, address, lat, lng|
      google.sites.find_or_initialize_by(name:).tap { it.update!(address:, lat:, lng:) }
    end
    office = site.("East Coast Office", "1 Bedok Reservoir Road, Singapore 479220", 1.31879, 103.917258)
    cbp = site.("CBP Tower 1", "1 Changi Business Park Central 1, Singapore 486036", 1.3343, 103.9637)
    wen = site.("WEN", "2 Jurong West Street 23, Singapore 648342", 1.3478, 103.7003)

    # One bus per route (no driver: the app shows the plate only), so the samples never clash with the Driver app's runs.
    bus = {}
    [ [ "PD7781C", 23, "Toyota", "Coaster" ], [ "PD7782A", 23, "Toyota", "Coaster" ], [ "PD7783Z", 13, "Toyota", "HiAce Commuter" ],
      [ "PD7784X", 23, "Toyota", "Coaster" ], [ "PD7785T", 13, "Toyota", "HiAce Commuter" ] ].each do |plate, seats, make, model|
      bus[plate] = Vehicle.kept.find_or_initialize_by(plate:).tap do |v|
        v.assign_attributes(seats:, make:, model:, year_made: 2024, vehicle_team: east) if v.new_record?
        v.fuel_type ||= "diesel"
        v.save!
      end.id
    end
    type = ->(seats) { VehicleType.find_by!(key: seats > 13 ? "mb23" : "van").id }

    stop = lambda do |position, name, lat, lng, note, use: "both", site: nil, sv: false|
      { position:, name:, lat:, lng:, driver_note: note, rider_note: note, use:, client_site_id: site&.id, street_view_url: sv ? street_view.(lat, lng) : nil }
    end
    routes = [
      { label: "ECO CBP", title: "East Coast to Changi Business Park", color: "#7B4BC0", plate: "PD7781C", no_fixed_bus: true,
        stops: [ stop.(0, "East Coast Office, Lobby A", 1.31879, 103.917258, "Taxi stand", use: "pu", site: office, sv: true),
                 stop.(1, "412 Bedok North Ave 2", 1.3292913, 103.9310907, "In front of 7-Eleven", sv: true),
                 stop.(2, "CBP Tower 1, Lobby", 1.3343, 103.9637, "Drop-off at the main entrance", use: "do", site: cbp) ],
        runs: ->(v) { runs_for.(1, "07:00", "09:00", 30, [ 0, 6, 22 ], v) + runs_for.(2, "17:30", "19:00", 30, [ 0, 16, 22 ], v) } },
      { label: "N", title: "CBP Regular Shuttle", color: "#C25E00", plate: "PD7782A",
        stops: [ stop.(0, "Expo MRT, Exit B", 1.3352, 103.9612, "Pick-up at the bus bay", use: "pu", sv: true),
                 stop.(1, "CBP Central 1", 1.3337, 103.9625, "Opposite the food court"),
                 stop.(2, "CBP Tower 1, Lobby", 1.3343, 103.9637, "Drop-off at the main entrance", use: "do", site: cbp) ],
        runs: ->(v) { runs_for.(1, "07:00", "09:30", 15, [ 0, 7, 12 ], v) + runs_for.(2, "17:00", "19:30", 15, [ 0, 5, 12 ], v) } },
      { label: "WEN LS", title: "Lakeside to WEN", color: "#3267D6", plate: "PD7783Z",
        stops: [ stop.(0, "Lakeside MRT, Exit A", 1.3443, 103.7209, "Bus stop outside Exit A", use: "pu", sv: true),
                 stop.(1, "Jurong West Ave 1", 1.343, 103.7105, "Bus bay opposite the market"),
                 stop.(2, "WEN, 2 Jurong West St 23", 1.3478, 103.7003, "Security gate drop-off", use: "do", site: wen) ],
        runs: ->(v) { runs_for.(1, "06:40", "09:20", 20, [ 0, 9, 18 ], v) + runs_for.(2, "17:00", "19:40", 20, [ 0, 9, 18 ], v) } },
      { label: "Punggol / Sengkang / Office", title: "Evening Express to Punggol", color: "#1E8E3E", plate: "PD7784X",
        stops: [ stop.(0, "East Coast Office, Lobby A", 1.31879, 103.917258, "Pick-up at the taxi stand", use: "pu", site: office),
                 stop.(1, "Sengkang MRT, Exit B", 1.3917, 103.8954, "Bus bay beside the mall", sv: true),
                 stop.(2, "Punggol MRT, Exit C", 1.4052, 103.9024, "Drop-off at the taxi stand", use: "do") ],
        runs: ->(v) { runs_for.(1, "18:00", "20:00", 30, [ 0, 25, 35 ], v) } },
      { label: "CBP LOOP", title: "CBP Lunch Loop", color: "#5F6B70", plate: "PD7785T",
        stops: [ stop.(0, "CBP Tower 1, Lobby", 1.3343, 103.9637, "Main entrance", use: "pu", site: cbp),
                 stop.(1, "Changi City Point", 1.3343, 103.9626, "Mall bus bay"),
                 stop.(2, "Expo MRT, Exit B", 1.3352, 103.9612, "Bus bay"),
                 stop.(3, "CBP Tower 1, Lobby", 1.3343, 103.9637, "Main entrance", use: "do", site: cbp) ],
        runs: ->(v) { runs_for.(1, "11:30", "14:00", 15, [ 0, 4, 8, 12 ], v) } }
    ]
    monday = Date.current.next_occurring(:monday)
    routes.each do |r|
      next if Trip.kept.exists?(client: google, route_label: r[:label], kind: "corporate_shuttle")

      runs = r[:runs].(bus.fetch(r[:plate]))
      Trips::Save.call(trip: Trip.new(label: "seed-app-#{r[:label].parameterize}"), user: admin, attributes: {
        kind: "corporate_shuttle", client_id: google.id, title: r[:title], route_label: r[:label], route_color: r[:color], starts_on: monday - 56,
        days: [ 1, 2, 3, 4, 5 ], end_mode: "never", vehicles_count: 1, shuttle_return: runs.any? { it[:direction] == 2 }, no_fixed_bus: !!r[:no_fixed_bus],
        price_by: "all", price_basis: "trip", trip_value: 1, calendar_id: calendar&.id, stops_attributes: r[:stops],
        vehicle_requirements_attributes: [ { vehicle_type_id: type.(Vehicle.find(bus.fetch(r[:plate])).seats), count: 1 } ],
        runs_attributes: runs, price_table: [ { row: "all", col: "all", amount: 40 } ]
      })
    end

    # H2: a sample photo on two stops (the app shows photos[0]; the others show Street View or no picture).
    [ [ "ECO CBP", "412 Bedok North Ave 2" ], [ "WEN LS", "Lakeside MRT, Exit A" ] ].each do |label, name|
      s = Trip.kept.find_by!(client: google, route_label: label).stops.find_by!(name:)
      s.photos.create!(photo: SeedFiles.open("app", "stop-sample.png"), position: 0) if s.photos.none?
    end
  end
end

# Taiwan: a second transport company running Google's shuttles there (the second region).
taipei = Company.find_or_initialize_by(code: "TSC").tap do |c|
  c.assign_attributes(name: "Taipei Star Coaches", short_name: "Taipei Star", country: "TW", timezone: "Asia/Taipei",
                      ops_email: "ops@taipeistar.tw", ops_phone: "+886 2 2720 1234")
  c.save!(validate: false) # TW is not open yet (config/presets/countries.yml): seed only
end
User.find_or_initialize_by(email: "ops@taipeistar.tw").tap do |u|
  u.assign_attributes(name: "Taipei Star Ops", role: :admin, owner: true, company: taipei)
  u.password = "Taipei123!" if u.new_record?
  u.save!
end

ActsAsTenant.with_tenant(taipei) do
  Time.use_zone(taipei.timezone) do
    admin = User.find_by!(email: "ops@taipeistar.tw")
    client = Client.kept.managed.find_or_initialize_by(name: "Google Taiwan").tap do |c|
      c.update!(kind: :company, contact_name: "Lin Mei-Hua", email: "transport-tw@google.com", billing_address: "No. 66, Sec. 1, Zhongxiao W. Rd., Taipei")
    end
    tpkd = client.sites.find_or_initialize_by(name: "TPKD").tap { it.update!(address: "Banqiao District, New Taipei City", lat: 25.013, lng: 121.468) }
    domain = ClientEmailDomain.find_or_initialize_by(company_id: taipei.id, client_id: client.id, domain: "google.com")
    domain.issue_link if domain.token_digest.nil?
    domain.update!(contact_name: "Lin Mei-Hua", contact_email: "lin.meihua@google.com", status: "live", sent_at: domain.sent_at || 20.days.ago,
                   sent_by: admin, confirmed_at: domain.confirmed_at || 19.days.ago, decided_at: domain.decided_at || 19.days.ago, decided_by_name: "Convoy (seed)")

    buses = [ [ "KAA-5821", 23 ], [ "KAA-5822", 23 ], [ "KAA-5823", 23 ] ].map do |plate, seats|
      Vehicle.kept.find_or_initialize_by(plate:).tap do |v|
        v.assign_attributes(seats:, make: "Hino", model: "Melpha", year_made: 2023) if v.new_record?
        v.fuel_type ||= "diesel"
        v.save!
      end.id
    end
    l2 = { name: "TPKD, L2 Entrance", lat: 25.013, lng: 121.468, driver_note: "L2 Entrance", rider_note: "L2 Entrance", use: "do", client_site_id: tpkd.id }
    at = ->(position, name, lat, lng, note, use: "both") { { position:, name:, lat:, lng:, driver_note: note, rider_note: note, use: } }
    [
      { label: "B", title: "Taipei City to Banqiao", color: "#3267D6", bus: buses[0],
        stops: [ at.(0, "TPE101, Xinyi Rd.", 25.0339, 121.5645, "Xinyi Rd. side", use: "pu"), at.(1, "MRT Banqiao", 25.0143, 121.4625, "Exit 2 bus bay"), l2.merge(position: 2) ],
        runs: ->(v) { runs_for.(1, "08:30", "08:30", 30, [ 0, 30, 55 ], v) + runs_for.(2, "16:30", "16:30", 30, [ 0, 25, 55 ], v) } },
      { label: "R", title: "Neihu to Banqiao", color: "#D93025", bus: buses[1],
        stops: [ at.(0, "MRT Neihu", 25.0837, 121.5945, "Exit 1", use: "pu"), at.(1, "MRT Yuanshan", 25.0713, 121.52, "Exit 2"), l2.merge(position: 2) ],
        runs: ->(v) { runs_for.(1, "08:15", "08:15", 30, [ 0, 40, 80 ], v) } },
      { label: "Y", title: "Xindian to Banqiao", color: "#F9AB00", bus: buses[2],
        stops: [ at.(0, "TP1 (B1), A side-right", 24.967, 121.541, "A side-right", use: "pu"), at.(1, "MRT Dapinglin, Zhongxing Rd.", 24.9829, 121.5414, "Zhongxing Rd."),
                 l2.merge(position: 2) ],
        runs: ->(v) { runs_for.(1, "08:10", "10:10", 30, [ 0, 30, 65 ], v) + runs_for.(2, "16:30", "19:30", 30, [ 0, 35, 65 ], v) } }
    ].each do |r|
      next if Trip.kept.exists?(client:, route_label: r[:label], kind: "corporate_shuttle")

      runs = r[:runs].(r[:bus])
      Trips::Save.call(trip: Trip.new(label: "seed-tw-#{r[:label].downcase}"), user: admin, attributes: {
        kind: "corporate_shuttle", client_id: client.id, title: r[:title], route_label: r[:label], route_color: r[:color], starts_on: Date.current.next_occurring(:monday) - 56,
        days: [ 1, 2, 3, 4, 5 ], end_mode: "never", vehicles_count: 1, shuttle_return: runs.any? { it[:direction] == 2 }, price_by: "all", price_basis: "trip",
        trip_value: 1, stops_attributes: r[:stops], vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "mb23").id, count: 1 } ],
        runs_attributes: runs, price_table: [ { row: "all", col: "all", amount: 40 } ]
      })
    end
  end
end

# Rachel Tan: the Taiwan link (invited by the Live domain) accepted, so Taiwan is a region of her Google shuttles.
account = AppIdentity.find_by!(kind: "email", value: "rachel.tan@google.com").app_account
ConvoyApp::Links::Match.call(account:)
link = ActsAsTenant.without_tenant { ClientRider.find_by!(app_account_id: account.id, company_id: taipei.id) }
ConvoyApp::Links::Answer.call(account:, kind: "shuttle", id: link.id, accept: true) if link.invited?
list = ConvoyApp::Shuttles::RouteList.call(account:)
puts "Convoy App Shuttles list: #{list[:routes].size} routes in #{list.dig(:region, :name)} (#{list[:sites].join(', ')}); " \
     "travelling: #{list[:travel].map { "#{it[:name]} #{it[:routes]} routes" }.join(', ')}"
