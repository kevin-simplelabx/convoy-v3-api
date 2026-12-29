# What the Convoy Driver app recorded on runs that are over: a disposal's start and end odometer, two runs the
# coordinator directed, a 30-minute extension the client signed for and the overtime after it (so Trip History shows the
# actuals, and the bus's next disposal pre-fills its start odometer).
with_company("SD") do
  TripOccurrence.where(kind: "disposal", status: "completed").where.not(vehicle_id: nil).includes(:trip, :disposal).find_each do |occ|
    next if occ.disposal

    start = occ.started_at || occ.starts_at
    booked = (occ.trip.hours.to_f * 60).round
    ended = start + (booked + 30 + 20).minutes # extended 30 min, then 20 min over: 15 billed
    d = occ.create_disposal!(company_id: occ.company_id, booked_minutes: booked, block_starts_at: occ.starts_at, started_at: start,
                             late_minutes: [ ((start - occ.starts_at) / 60).floor, 0 ].max, start_odometer: 45_210, extension_minutes: 30,
                             ended_at: ended, end_odometer: 45_252, released_by: "Alex Hwang | coordinator", km: 42)
    d.runs.create!(started_at: start + 10.minutes, ended_at: start + 35.minutes, from_road: "Marina Boulevard", to_road: "Shenton Way", pax: 12)
    d.runs.create!(started_at: start + 4.hours, ended_at: start + 4.hours + 40.minutes, from_road: "Shenton Way", to_road: "Bayfront Avenue", pax: 11)
    d.extensions.create!(at: start + (booked - 20).minutes, from_minutes: 0, to_minutes: 30, signed_by: "Alex Hwang", operations_told: true)
    figures = d.figures
    d.update!(used_minutes: figures[:used_minutes], overtime_minutes: figures[:overtime_minutes])
    occ.update_columns(driver_end: "completed", end_on_board: 0) # rubocop:disable Rails/SkipsModelValidations
  end
end

# Switch Vehicle: Eric Pang and Frankie Ho swap buses tomorrow from 12:00 (both see the switch card) and go back to
# their own bus the day after (00:00), so Eric's runs stay on PD997M on later days. Eric's handover inspection of his
# bus yesterday morning (six photos, the back one marked up, one photo to highlight).
with_company("SD") do
  eric = Driver.find_by(phone: "+6592104100")
  frankie = Driver.find_by(phone: "+6592474471")
  eric_bus = Vehicle.kept.find_by(plate: "PD997M")
  frankie_bus = Vehicle.kept.find_by(plate: "PC7939R")
  if eric && frankie && eric_bus && frankie_bus
    today = Date.current
    tomorrow = today + 1
    put = lambda do |bus, on, minute, driver|
      entry = bus.driver_schedules.find_or_initialize_by(starts_on: on, start_time: minute)
      entry.update!(driver:) unless entry.driver_id == driver.id
    end
    # Each on their own bus when today starts (a database seeded before this rule kept the last switch for good).
    { eric_bus => eric, frankie_bus => frankie }.each do |bus, driver|
      held = bus.driver_schedules.select { it.started_by?(today, 0) }.max_by(&:sort_key)
      put.(bus, today, 0, driver) unless held&.driver_id == driver.id
    end
    put.(eric_bus, tomorrow, 720, frankie)
    put.(frankie_bus, tomorrow, 720, eric)
    put.(eric_bus, tomorrow + 1, 0, eric)
    put.(frankie_bus, tomorrow + 1, 0, frankie)
    # Runs take the new drivers now (the schedule's own job runs in the background).
    [ eric_bus, frankie_bus ].each { Occurrences::RefreshDrivers.call(vehicle_id: it.id, from: today) }
    # the bell line, for a switch entry changed rather than created (only a new entry rings it)
    [ [ frankie_bus, eric ], [ eric_bus, frankie ] ].each do |bus, driver|
      entry = bus.driver_schedules.find_by(starts_on: tomorrow, start_time: 720)
      next if DriverNotification.exists?(driver:, kind: "vehicle_assigned", vehicle: bus, created_at: today.beginning_of_day..)

      DriverApp::RunNotifications.vehicle_assigned(entry)
    end

    account = DriverAccount.find_by(phone: eric.phone)
    at = (Date.current - 1).in_time_zone.change(hour: 6, min: 20)
    unless VehicleHandover.exists?(driver: eric, at:)
      h = VehicleHandover.create!(company_id: eric.company_id, vehicle: eric_bus, driver_account: account, driver: eric, client_id: SecureRandom.uuid,
                                  at:, declared_at: at, note: "Small scratch on the rear bumper")
      VehicleHandover::SIDES.each_with_index do |side, i|
        h.photos.create!(side:, photo: SeedFiles.open("fleet", "bus-#{(i % 4) + 1}.png"),
                         marks: side == "back" ? [ { kind: "circle", x: 120, y: 200, r: 30 } ] : [])
      end
    end
    h = VehicleHandover.find_by(driver: eric, at:)
    if h && h.photos.none?(&:highlight?)
      h.photos.create!(side: VehicleHandover::HIGHLIGHT, photo: SeedFiles.open("fleet", "bus-4.png"),
                       marks: [ { kind: "circle", x: 260, y: 140, rx: 40, ry: 28, color: "#E53935" } ])
    end
  end
end

# Driver app sample accounts have runs every day from rules the daily occurrence job extends (not dated rows): Eric
# Pang's disposal every morning on PD997M (08:00–11:30), an afternoon transfer on Frankie Ho's PC7939R, which Eric
# drives tomorrow after the switch above, and a run sub-contracted by Eastern Coaches on PD997M (16:00–16:45, from a week
# back) whose main contractor requires its own driver app (Continue on Eastern Coaches / Stay on Convoy Driver App; Frankie has it tomorrow). School runs (Ah Beng, Lee Kok Wah, Siti Nurhaliza) follow the MOE calendar.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  type = VehicleType.find_by!(key: "van")
  {
    "seed-driver-disposal" => {
      kind: "disposal", client_id: Client.kept.find_by!(name: "DBS Bank").id, title: "DBS Roadshow Disposal", start_time: "08:00", hours: 3.5,
      end_time: nil, hourly_rate: true, price: 75, pax: 6, plate: "PD997M",
      stops_attributes: [ { position: 0, name: "DBS Asia Central", address: "12 Marina Boulevard, Singapore 018982", lat: 1.2795, lng: 103.8540, use: "pu" } ]
    },
    "seed-driver-transfer" => {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Google Asia Pacific").id, title: "MBC to Changi T3 Staff Transfer", start_time: "14:00",
      end_time: "14:50", price: 120, pax: 8, plate: "PC7939R",
      stops_attributes: [
        { position: 0, name: "Mapletree Business City", address: "70 Pasir Panjang Road, Singapore 117371", lat: 1.2747, lng: 103.7993, use: "pu" },
        { position: 1, name: "Changi Airport T3", address: "65 Airport Boulevard, Singapore 819663", lat: 1.3554, lng: 103.9862, use: "do" }
      ]
    },
    "seed-driver-contractor" => {
      kind: "ad_hoc", client_id: Client.kept.find_by!(name: "Eastern Coaches").id, title: "NYP Industry Visit",
      client_end_customer_id: Client.kept.find_by!(name: "Eastern Coaches").end_customers.find_by!(name: "Nanyang Polytechnic").id,
      start_time: "16:00", end_time: "16:45", price: 140, pax: 10, plate: "PD997M", require_contractor_app: true,
      contractor_contact_name: "Mr Goh", contractor_contact_phone: "+65 6345 6789",
      stops_attributes: [
        { position: 0, name: "Nanyang Polytechnic", address: "180 Ang Mo Kio Avenue 8, Singapore 569830", lat: 1.3801, lng: 103.8489, use: "pu" },
        { position: 1, name: "Gardens by the Bay", address: "18 Marina Gardens Drive, Singapore 018953", lat: 1.2816, lng: 103.8636, use: "do" }
      ]
    }
  }.each do |label, attrs|
    next if Trip.kept.exists?(label:)

    bus = Vehicle.kept.find_by!(plate: attrs.delete(:plate))
    # the contractor's run from a week back, so one past run can be driven in its app (below)
    starts_on = label == "seed-driver-contractor" ? Date.current - 7 : Date.current
    Trips::Save.call(trip: Trip.new(label:), user: admin, attributes: attrs.merge(
      starts_on:, days: Trip::WEEKDAYS.to_a, end_mode: "never", vehicle_requirements_attributes: [ { vehicle_type_id: type.id, count: 1 } ],
      vehicle_slots_attributes: [ { slot_no: 1, vehicle_id: bus.id } ]
    ))
  end
end

# Eric Pang's last NYP Industry Visit before today was driven in Eastern Coaches' app (Continue on Eastern Coaches, then
# Completed on the contractor's app): contractor.choice on Trip Details / Trip History. The run (and any run of his still
# on the road that day, e.g. a test on staging) is put back to not driven first, as for Siti below.
with_company("SD") do
  eric = Driver.find_by!(phone: "+6592104100")
  trip = Trip.kept.find_by!(label: "seed-driver-contractor")
  complete_past_runs
  past = TripOccurrence.where(trip:, date: ...Date.current).where.not(status: %w[removed cancelled skipped])
  unless past.exists?(contractor_app_choice: "contractor", driver_end: "completed")
    occ = past.order(date: :desc).first
    if occ
      reset = lambda do |run, status|
        [ OccurrenceStopEvent, OccurrenceLegEvent, OccurrencePassenger, DriverAppAction, OccurrenceStatusChange ].each { it.where(occurrence_id: run.id, occurrence_date: run.date).delete_all }
        run.update_columns(status:, completed_via: ("auto" if status == "completed"), started_at: nil, ended_at: nil, driver_end: nil, driver_end_reason: nil, end_on_board: nil, # rubocop:disable Rails/SkipsModelValidations
                           contractor_app_choice: nil, contractor_app_chosen_at: nil)
      end
      while (left = DriverApp::Runs.on_the_road(eric, on: occ.date)) && left.id != occ.id
        reset.(left, "completed")
      end
      reset.(occ, "scheduled")
      occ.update_columns(driver_id: eric.id, vehicle_id: Vehicle.kept.find_by!(plate: "PD997M").id) # rubocop:disable Rails/SkipsModelValidations
      account = DriverAccount.for_phone!(eric.phone).tap(&:link_memberships!)
      drive = lambda do |step, action, at, **params|
        DriverApp::Drive.call(account:, member: eric, occ: occ.reload, action:,
                              params: { client_id: Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "seed-driver-contractor-#{occ.id}-#{step}"), at: at.iso8601, **params })
      end
      drive.("start", :start, occ.starts_at - 5.minutes)
      drive.("choice", :app_choice, occ.starts_at - 4.minutes, choice: "contractor")
      drive.("complete", :complete, occ.ends_at, on_contractor_app: true)
    end
  end
end

# A second parent phone on the Red Swastika AM 13 route list (Lee Kok Wah's School Run): parent_phone2 in the Driver
# app. School Bus routes have one parent contact only.
with_company("SD") do
  student = TripStopStudent.joins(:trip_stop).find_by(name: "Lim Jia Hui", trip_stops: { trip_id: Trip.kept.find_by(label: "seed-school-run")&.id })
  student.update!(phone2: "81234567") if student && student.phone2.blank?
end

# Kumar s/o Rajan's next run is driven by Shao Dong (Driver Away): Kumar sees it as Replaced. A replacement is dated,
# so each seed gives his next run one unless it already has it.
with_company("SD") do
  kumar = Driver.find_by(phone: "+6590012233")
  cover = Driver.kept.active.find_by(name: "Shao Dong")
  if kumar && cover
    upcoming = TripOccurrence.where(date: Date.current..(Date.current + 7)).where(starts_at: Time.current..).where.not(status: %w[removed cancelled])
    run = upcoming.where(driver_id: kumar.id).or(upcoming.where(original_driver_id: kumar.id)).order(:starts_at).first
    if run && run.driver_id == kumar.id
      Replacements::Save.call(replacement: Replacement.new, occurrence: run, user: User.find_by!(email: "ops@simpledrive.sg"),
                              attributes: { kind: "drv", scope: "run", driver_id: cover.id, reason: "Seed sample: Kumar on leave" })
    end
  end
end

# Notices from SimpleDrive Operations to every driver (the bell): a route change to acknowledge, and the new depot map.
with_company("SD") do
  [
    { kind: "ack", title: "Route change from Friday: Siglap Road side gate closed",
      summary: "St. Stephen's School closes the side gate for works. Drop off at the main gate on Siglap View. Please acknowledge.",
      body: "From Friday the Siglap Road side gate is closed for about three weeks. Route 3 ends at the main gate on Siglap View instead: " \
            "turn in at the second gate, drop at bay 2, exit via Siglap Road. The attendant walks the children in from bay 2. Timing stays " \
            "the same; expect two extra minutes at the gate on the first days.",
      image_caption: "Main gate and bay 2 (photo from the school)", link_label: "Open the new gate map", link_url: "https://simpledrive.sg/maps/sss-gate",
      starts_at: 1.day.ago.change(hour: 8, min: 10) },
    { kind: "view", title: "New depot map and parking bays", summary: "Buses 20 to 48 park in the new row behind the wash bay from Monday.",
      body: "The depot has a new row of bays behind the wash bay. Buses 20 to 48 park there from Monday; the old row near the office becomes " \
            "the visitor area. Your bay number is on the windscreen sticker. Reverse in, keys to the office as usual.",
      image_caption: "Depot plan with the new row marked", link_label: "Depot map (PDF)", link_url: "https://simpledrive.sg/depot",
      starts_at: 2.days.ago.change(hour: 16, min: 30) }
  ].each do |attrs|
    notice = DriverNotice.find_or_initialize_by(title: attrs[:title])
    next if notice.persisted?

    notice.update!(**attrs, from_name: "SimpleDrive Operations", image: SeedFiles.open("fleet", "bus-1.png"))
    DriverNotices::Publish.call(notice:)
  end
end

# How Siti Nurhaliza ended her last runs in the Driver app (Plan / Trip Details show the record): the School Bus run left
# its first point with a child not boarded, skipped the next point and was completed with feedback; a shuttle force
# ended after its first point (Accident); the next shuttle was skipped before the start.
# Days: the last school day before the seed for the School Bus run (not "yesterday": weekends and school holidays have
# no school run), the last day before the seed with two of her shuttles for the others.
# Other seeds and the live simulator write on the same past runs first (92_trip_history completes them, 94_shuttle_report
# adds stop events, Telematics::Simulate ticks the children, the Vehicle History step below marks them driven). So a run
# already showing its record is left alone; any other run is put back to never driven (everything those wrote, and what
# an older version of this seed drove, removed) and driven again through DriverApp::Drive. The seed fails if a record
# is still missing afterwards.
with_company("SD") do
  siti = Driver.find_by!(phone: "+6590034455")
  account = DriverAccount.for_phone!(siti.phone).tap(&:link_memberships!)
  past = TripOccurrence.where(date: ...Date.current).where.not(status: "removed")
  # Cancelled by the office or the client: not hers to drive. Skipped by her (driver_end skipped): this seed's own record.
  usable = ->(scope) { scope.where.not(status: "cancelled").or(scope.where(driver_end: "skipped")) }

  # AM 1 is Siti's from the day 45_school_bus put it on her bus; on a database seeded before that, the run of the chosen
  # day may still be another driver's, never driven in the app: it becomes hers. `in_use` alone is ambiguous once a later
  # plan is scheduled ahead (also in_use, but not running yet): running_between picks the one actually running today.
  am1 = School.find_by!(name: "St. Stephen's School").plans.where(session: "am").running_between(Date.current, Date.current).sole.routes.find_by!(number: 1)
  bus = usable.(past.where(school_route: am1)).order(date: :desc).first
  if bus && bus.driver_id != siti.id && bus.started_at.nil?
    bus.update_columns(driver_id: siti.id, vehicle_id: Vehicle.kept.find_by!(plate: "PC8841T").id) # rubocop:disable Rails/SkipsModelValidations
  end
  mine = usable.(past.where(driver: siti, kind: "corporate_shuttle"))
  day = mine.group(:date).having("count(*) >= 2").maximum(:date)&.keys&.max
  shuttles = day ? mine.where(date: day).order(:start_time, :id).first(2) : []
  raise "Siti's ended runs: no St. Stephen's AM 1 run before today" unless bus
  raise "Siti's ended runs: no day before today with two of her shuttles" unless shuttles.size == 2

  events = ->(occ) { OccurrenceStopEvent.where(occurrence_id: occ.id, occurrence_date: occ.date) }
  # A record driven before the attendance positions (30/11) has ticks without a point: it is driven again.
  unplaced = ->(occ) { OccurrencePassenger.where(occurrence_id: occ.id, occurrence_date: occ.date, board_position: nil).where.not(boarded_at: nil).exists? }
  recorded = {
    bus: ->(occ) { occ.driver_end == "completed" && events.(occ).where("left_early_missing > 0").exists? && events.(occ).exists?(skipped: true) && !unplaced.(occ) },
    forced: ->(occ) { occ.driver_end == "forced" },
    skipped: ->(occ) { occ.driver_end == "skipped" }
  }
  reset = lambda do |occ|
    events.(occ).delete_all
    OccurrencePassenger.where(occurrence_id: occ.id, occurrence_date: occ.date).delete_all
    DriverAppAction.where(occurrence_id: occ.id, occurrence_date: occ.date).delete_all
    OccurrenceStatusChange.where(occurrence_id: occ.id, occurrence_date: occ.date).delete_all
    OccurrenceLegEvent.where(occurrence_id: occ.id, occurrence_date: occ.date).delete_all
    occ.update_columns(status: "scheduled", completed_via: nil, started_at: nil, ended_at: nil, driver_end: nil, driver_end_reason: nil, end_on_board: nil, # rubocop:disable Rails/SkipsModelValidations
                       cancelled_at: nil, max_delay_minutes: nil, overridden_fields: occ.overridden_fields - [ "status" ])
  end
  # A run of hers still on the road on those days (started in the app and never ended, e.g. a test on staging) blocks
  # Start: it is put back to not driven (completed without a start, as the 5-minute job left a past run before V8-A2).
  [ bus.date, day ].uniq.each do |d|
    while (left = DriverApp::Runs.on_the_road(siti, on: d))
      reset.(left)
      left.update_columns(status: "completed", completed_via: "auto") # rubocop:disable Rails/SkipsModelValidations
    end
  end
  drive = lambda do |occ, step, action, at, **params|
    DriverApp::Drive.call(account:, member: siti, occ: occ.reload, action:,
                          params: { client_id: Digest::UUID.uuid_v5(Digest::UUID::OID_NAMESPACE, "seed-driver-end-#{occ.id}-#{step}"), at: at.iso8601, **params })
  end

  unless recorded[:bus].(bus)
    reset.(bus)
    t = bus.starts_at
    points = Occurrences::Stops.detailed(bus).reject { it[:waypoint] }
    kids = Occurrences::Passengers.call(bus.reload, points:).select { it[:state] == "expected" }
    raise "Siti's ended runs: no child to leave behind at the first point of #{bus.date}" if kids.none? { it[:pickup_position] == points.first[:position] }

    drive.(bus, "start", :start, t - 5.minutes)
    points[0..-2].each_with_index do |p, i|
      at = t + (i * 8).minutes
      if i == 1
        drive.(bus, "skip-#{i}", :skip_stop, at, position: p[:position], reason: "Passengers are late")
        next
      end
      drive.(bus, "arrive-#{i}", :arrive, at, position: p[:position])
      here = kids.select { it[:pickup_position] == p[:position] }
      here = here.drop(1) if i.zero? # one child not at the point: the driver leaves anyway
      drive.(bus, "board-#{i}", :attendance, at + 1.minute, marks: here.map { { id: it[:id], state: "boarded", method: "tick" } }) if here.any?
      drive.(bus, "leave-#{i}", :leave, at + 3.minutes, position: p[:position], force: true)
    end
    drive.(bus, "arrive-last", :arrive, bus.ends_at - 2.minutes, position: points.last[:position])
    drive.(bus, "complete", :complete, bus.ends_at, feedback: "Waited at the first point, one child did not come down")
  end

  forced, skipped = shuttles
  unless recorded[:forced].(forced)
    reset.(forced)
    t = forced.starts_at
    first = Occurrences::Stops.detailed(forced).reject { it[:waypoint] }.first
    drive.(forced, "start", :start, t - 15.minutes)
    if Occurrences::Legs.open_before(forced.reload)&.kind == "standby" # the shuttle's standby bay first (Point 1 is refused until it is left)
      drive.(forced, "standby-arrive", :standby_arrive, t - 12.minutes)
      drive.(forced, "standby-leave", :standby_leave, t - 3.minutes)
    end
    drive.(forced, "arrive-0", :arrive, t, position: first[:position])
    drive.(forced, "leave-0", :leave, t + 2.minutes, position: first[:position], boarded: 9, alighted: 0)
    drive.(forced, "force-end", :force_end, t + 12.minutes, reason: "Accident", called_operations: true,
                                                              feedback: "Minor collision at the junction, nobody hurt. Passengers walked to the office")
  end
  unless recorded[:skipped].(skipped)
    reset.(skipped)
    drive.(skipped, "skip", :skip, skipped.starts_at - 20.minutes, reason: "Traffic Congestion")
  end

  { bus:, forced:, skipped: }.each { |k, occ| raise "Siti's ended runs: the #{k} record on #{occ.date} did not come out" unless recorded[k].(occ.reload) }
  puts "  Siti's ended runs: School Bus #{bus.date}, shuttles #{day}"
end

# Vehicle History (the buses driven each day) counts runs started in the app. Siti's and Tony Tan's runs of the five
# days before yesterday, completed by the job without a start, are marked as driven: started 5 minutes early, ended at
# the last arrival (94_shuttle_report's stop events) or the planned end.
with_company("SD") do
  [ Driver.find_by(phone: "+6590034455"), OperatorDriver.find_by(phone: "+6595807810") ].compact.each do |member|
    col = member.is_a?(OperatorDriver) ? :operator_driver_id : :driver_id
    TripOccurrence.where(col => member.id, date: (Date.current - 6)...(Date.current - 1), status: "completed", started_at: nil, ended_at: nil)
                  .includes(:stop_events).each do |occ|
      ended = [ occ.ends_at, *occ.stop_events.filter_map(&:arrived_at) ].max
      occ.update_columns(started_at: occ.starts_at - 5.minutes, ended_at: ended, driver_end: occ.driver_end || "completed", end_on_board: 0) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end

# Shift log (V5-A1, periods): Eric Pang worked the last five working days (one shift past midnight) and is off now; Tony
# Tan (managed driver) is on shift since 06:12 today. Rebuilt only when the account has no seeded period yet (marked by
# start_event_id "seed-…"), so a re-seed keeps what the app added.
seed_shifts = lambda do |account, periods|
  next if account.shifts.where("start_event_id LIKE 'seed-%'").exists?

  account.shifts.delete_all
  periods.each_with_index do |(from, to), i|
    account.shifts.create!(started_at: from, ended_at: to, start_source: "manual", end_source: to && "manual", start_event_id: "seed-#{account.id}-#{i}")
  end
end
if (eric = DriverAccount.find_by(phone: PhoneNormalizer.call("+6592104100")))
  days = (1..10).map { Date.current - it }.reject(&:sunday?).first(5).reverse
  hours = [ [ "05:52", "14:40" ], [ "06:05", "13:55" ], [ "15:30", "01:10" ], [ "05:38", "14:12" ], [ "06:10", "15:05" ] ]
  periods = days.zip(hours).map do |day, (from, to)|
    start = Time.zone.parse("#{day} #{from}")
    finish = Time.zone.parse("#{day} #{to}")
    [ start, finish < start ? finish + 1.day : finish ]
  end
  periods.last[1] = [ periods.last[1], 5.minutes.ago ].min
  seed_shifts.(eric, periods)
end
if (tony = DriverAccount.find_by(phone: PhoneNormalizer.call("+6595807810")))
  since = Time.current.change(hour: 6, min: 12)
  since -= 1.day if since > Time.current
  seed_shifts.(tony, [ [ since - 1.day - 25.minutes, since - 1.day + 8.hours + 10.minutes ], [ since, nil ] ])
end

# Driver app status messages (V6-B1): Tony Tan is On Shift with the phone's location permission off (loc perm, Live Map: Location
# Off); Eric Pang (a bus driver) is Off Shift. Refreshed on every seed (received a minute ago); the rows are overwritten, no history.
[ [ "+6595807810", true, "perm", { loc: "off", always: false, batt: true, notif: true } ],
  [ "+6592104100", false, "ok", { loc: "precise", always: true, batt: true, notif: true } ] ].each do |phone, shift, loc, perm|
  next unless (account = DriverAccount.find_by(phone: PhoneNormalizer.call(phone)))

  row = account.app_status || account.build_app_status
  row.loc_since = 20.minutes.ago if row.new_record? || row.loc != loc
  row.update!(shift:, loc:, perm_location: perm[:loc], perm_always: perm[:always], perm_battery: perm[:batt], perm_notifications: perm[:notif],
              reported_at: 1.minute.ago, received_at: 1.minute.ago)
end

# Live Map Off Shift (V6-B2): Kumar s/o Rajan, default driver of the phone bus PD3318K (his run today is driven by Shao Dong),
# worked yesterday 06:00–15:00 and is Off Shift since (ring off_shift). Tony Tan's PC7475L shows Location Off (perm, above).
with_company("SD") do
  kumar = Driver.find_by(phone: "+6590012233") or next
  account = DriverAccount.for_phone!(kumar.phone).tap(&:link_memberships!)
  account.update!(name: account.name || kumar.name, phone_verified_at: account.phone_verified_at || Time.current)
  day = Date.yesterday
  seed_shifts.(account, [ [ Time.zone.parse("#{day} 06:00"), Time.zone.parse("#{day} 15:00") ] ])
end

# Live Map, On Shift No Vehicle (V4-A4): Haziq Rahman (own driver, no default vehicle) is on shift since this morning with a
# place and a phone model. The place is moved to "a minute ago" on every seed so the sample stays live.
with_company("SD") do
  company = ActsAsTenant.current_tenant
  haziq = Driver.find_or_initialize_by(phone: "+6590077811")
  haziq.update!(name: "Haziq Rahman", status: :active) if haziq.new_record?
  account = DriverAccount.for_phone!(haziq.phone).tap(&:link_memberships!)
  account.update!(name: account.name || haziq.name, phone_verified_at: account.phone_verified_at || Time.current)
  since = Time.current.change(hour: 7, min: 15)
  since -= 1.day if since > Time.current
  seed_shifts.(account, [ [ since, nil ] ])
  place = account.location || account.build_location
  place.update!(lat: 1.2816, lng: 103.8636, gps_signal: "good", recorded_at: 1.minute.ago, company_id: company.id,
                speed_kmh: 0, heading: nil, accuracy_m: 8, approximate: false, mock: false, device_status: "parked") # Live Map ring: Parked (V5-D2)
  jwt = account.jwts.find_by("jti LIKE 'seed-haziq-%'") ||
        account.jwts.create!(jti: "seed-haziq-#{SecureRandom.hex(4)}", exp: 27.days.from_now, name: "iPhone 15", last_used_at: Time.current)
  DriverDevice.find_or_initialize_by(driver_jwt: jwt).update!(driver_account: account, platform: "ios", push_token: "seed-haziq-push-token", model: "iPhone 15")
end
