# What the public booking page may send (V7-E2): the booking form's fields minus what only the office sets (client, site,
# End Customer, title, standby areas, trip label, adults, wait minutes). Days and trips are always new (no ids). Free text
# is capped so a stranger can't store pages of it.
module PublicBookingForms
  module RequestParams
    BOOKING_FIELDS = %i[coordinator_name coordinator_org coordinator_email coordinator_phone po_number cost_centre notes].freeze
    TRIP_FIELDS = (Bookings::TripBuilder::FIELDS - %i[label adults wait_minutes]).freeze
    TRIP_PERMIT = [ *TRIP_FIELDS, { points: Bookings::TripBuilder::POINT_PERMIT }, { back_points: Bookings::TripBuilder::POINT_PERMIT },
                    { vehicles: %i[vehicle_type_id count] } ].freeze
    PERMIT = [ *BOOKING_FIELDS, { days: [ :date, { trips: TRIP_PERMIT } ] } ].freeze

    # Longest text per field (characters).
    BOOKING_MAX = { coordinator_name: 120, coordinator_org: 120, coordinator_email: 254, coordinator_phone: 30, po_number: 60,
                    cost_centre: 60, notes: 2000 }.freeze
    TRIP_MAX = { flight_number: 12, terminal: 10, signboard_name: 80, contact_name: 120, contact_phone: 30, note: 1000 }.freeze
    POINT_MAX = { name: 200, address: 300, note: 500 }.freeze
    LABELS = { coordinator_name: "Your name", coordinator_org: "Company", coordinator_email: "Email", coordinator_phone: "Mobile",
               po_number: "PO number", cost_centre: "Cost centre", notes: "Notes", flight_number: "Flight", terminal: "Terminal",
               signboard_name: "Name on the sign", contact_name: "Contact on the day", contact_phone: "Contact mobile",
               note: "Note", name: "Point", address: "Address" }.freeze

    module_function

    # The first text over its limit, as an error message, else nil.
    def too_long(params)
      found = over(params, BOOKING_MAX)
      Array(params[:days]).each do |day|
        Array(day[:trips]).each do |trip|
          found ||= over(trip, TRIP_MAX)
          (Array(trip[:points]) + Array(trip[:back_points])).each { found ||= over(it, POINT_MAX) }
        end
      end
      found
    end

    def over(hash, limits)
      key, max = limits.find { |k, m| hash[k].to_s.length > m }
      "#{LABELS[key]}: up to #{max} characters" if key
    end
  end
end
