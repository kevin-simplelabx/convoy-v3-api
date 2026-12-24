# V7-E2: a full request sent through SimpleDrive's Public Booking Form page (PublicBookingForms::Submit, as the page
# sends it): two days, a return trip with a stop and a road pin, an airport arrival with meet and greet, luggage, a
# contact on the day, PO, cost centre, notes and one file. No client yet: Trips > Bookings > Pending, "(public form)".
# Left alone once it exists.
with_company("SD") do
  next if Booking.from_public.exists?(coordinator_email: "lena.tan@example.com")

  form = PublicBookingForm.sole
  van, big = PublicBookingForms::Settings.new(form).vehicle_type_ids.first(2)
  big ||= van
  file = ActionDispatch::Http::UploadedFile.new(tempfile: File.open(Rails.root.join("db/seeds/files/insurance/PC7475L-insurance.pdf")),
                                                filename: "itinerary.pdf", type: "application/pdf")
  first = Date.current + 21
  params = {
    coordinator_name: "Lena Tan", coordinator_org: "Orchid Events", coordinator_email: "lena.tan@example.com",
    coordinator_phone: "+65 9333 4455", po_number: "OE-2041", cost_centre: "Events", notes: "Guests of a wedding. Please be on time.",
    days: [
      { date: first.iso8601, trips: [
        { kind: "two_way", start_time: "16:00", return_time: "23:30", pax: 20, luggage_on: false,
          points: [ { name: "Shangri-La Hotel", lat: 1.3112, lng: 103.8268, use: "pu", note: "Main lobby" },
                    { name: "Orchard MRT Station", lat: 1.3040, lng: 103.8320, use: "both" },
                    { name: "Gardens by the Bay", lat: 1.2816, lng: 103.8636, use: "do", vias: [ { lat: 1.2925, lng: 103.8520 } ] } ],
          vehicles: [ { vehicle_type_id: big, count: 1 } ], note: "Wedding guests, smart dress" }
      ] },
      { date: (first + 1).iso8601, trips: [
        { kind: "airport", airport_direction: "arrival", terminal: "T3", flight_number: "SQ 321", meet_and_greet: true, signboard_name: "Orchid Events",
          start_time: "07:15", pax: 4, luggage_on: true, luggage_large: 4, luggage_oversized: 1, contact_name: "Ben Lim", contact_phone: "+65 9444 5566",
          points: [ { name: "Changi Airport Terminal 3", lat: 1.3564, lng: 103.9873, use: "pu" }, { name: "Shangri-La Hotel", lat: 1.3112, lng: 103.8268, use: "do" } ],
          vehicles: [ { vehicle_type_id: van, count: 1 } ] }
      ] }
    ]
  }
  PublicBookingForms::Submit.call(form:, params:, files: [ file ])
end
