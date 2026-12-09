# Driver gap list 1.2–1.7 and Skip Trip (V3 I3 / I5), sample data for the Driver app:
#   1.4  nothing to add: the DBS Roadshow evening disposal (46_bookings, 3 days) already gives Day n of 3 (Day 3 on today + 2)
#   1.5  a second parent contact with a name (Lee Kok Wah's School Run list: Mr Lim); the marks already on past runs become
#        the history behind the TODAY list (occurrence_passenger_events), Bus Not Required comes from the parents' absences
#   1.6  Eric's handover yesterday: marks on the Front and Left side photos as well as the Back one
# Idempotent.
with_company("SD") do
  student = TripStopStudent.joins(:trip_stop).find_by(name: "Lim Jia Hui", trip_stops: { trip_id: Trip.kept.find_by(label: "seed-school-run")&.id })
  student.update!(phone2_name: "Mr Lim") if student&.phone2.present? && student.phone2_name.blank?

  # Marks written before the history existed (or by a seed straight into occurrence_passengers): one event per tick.
  OccurrencePassenger.where.not(state: "not_boarding").find_each do |m|
    next if OccurrencePassengerEvent.exists?(occurrence_id: m.occurrence_id, occurrence_date: m.occurrence_date, passenger_key: m.passenger_key)

    role = m.source == "office" ? "office" : "driver"
    how = ->(method) { method.in?(%w[qr card palm]) ? "scan" : "tick" }
    rows = []
    rows << { kind: "boarded", at: m.boarded_at, position: m.board_position, how: how.(m.board_method) } if m.boarded_at
    rows << { kind: "alighted", at: m.alighted_at, position: m.alight_position, how: how.(m.alight_method) } if m.alighted_at
    rows << { kind: "not_boarded", at: m.updated_at, position: nil, how: "not_boarded" } if m.state == "not_boarded"
    rows.each do |r|
      OccurrencePassengerEvent.create!(company_id: m.company_id, occurrence_id: m.occurrence_id, occurrence_date: m.occurrence_date,
                                       passenger_key: m.passenger_key, by_name: m.marked_by, by_role: role, **r)
    end
  end

  account = DriverAccount.find_by(phone: "+6592104100")
  if account
    h = VehicleHandover.where(driver_account: account).order(:at).first
    { "front" => [ { kind: "circle", x: 200, y: 90, r: 26, color: "#E53935" } ],
      "left" => [ { kind: "path", d: "M60 150 L140 170 L220 150", color: "#1E88E5" } ] }.each do |side, marks|
      photo = h&.photos&.find_by(side:)
      photo.update!(marks:) if photo && photo.marks.blank?
    end
  end
  end
