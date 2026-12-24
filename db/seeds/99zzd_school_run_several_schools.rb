# V7-G2: a School Run serving two schools. One afternoon bus takes St. Stephen's School (MOE School Calendar) and
# Bedok Green Primary School (its own calendar: the MOE holidays plus a Founders' Day and a No School day in January,
# when only St. Stephen's runs) home to Bedok. Charged S$2,000 a month, Who Do You Bill? by amount: St. Stephen's
# S$1,200 and Bedok Green S$800 (two invoices); Bedok Green's Charge for No School Days is off, so it pays nothing on its
# closed days. Stops and students are marked with their school. Safe to run twice (found by name / label).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  sss = Client.kept.find_by!(name: "St. Stephen's School")
  bedok = Client.managed.find_or_initialize_by(name: "Bedok Green Primary School")
  if bedok.new_record?
    bedok.update!(kind: :company, contact_name: "Mrs Koh Li Ping", phone: "+65 6449 1234", email: "admin@bedokgreenpri.edu.sg",
                  billing_address: "1 Bedok South Avenue 2, Singapore 469317")
  end

  cal = Calendar.find_or_create_by!(name: "Bedok Green Primary Calendar") { |c| c.kind = :school }
  cal.apply_moe_preset!
  cal.days.find_or_create_by!(kind: :hol, starts_on: "2027-01-15", ends_on: "2027-01-15") { |d| d.label = "Founders' Day" }
  cal.days.find_or_create_by!(kind: :ns, starts_on: "2027-01-22", ends_on: "2027-01-22") { |d| d.label = "Staff Training Day" }

  next if Trip.kept.exists?(label: "seed-two-schools")

  moe = Calendar.kept.own.find_by!(name: "MOE School Calendar")
  Trips::Save.call(trip: Trip.new(label: "seed-two-schools"), user: admin, attributes: {
    kind: "school_run", direction: "home", title: "St. Stephen's + Bedok Green PM 13",
    starts_on: Date.new(2027, 1, 4), days: [ 1, 2, 3, 4, 5 ], end_mode: "date", ends_on: Date.new(2027, 11, 19),
    start_time: "13:40", end_time: "14:35", price: 2000, price_basis: "month",
    schools: [ { client_id: sss.id, calendar_id: moe.id }, { client_id: bedok.id, calendar_id: cal.id, charge_no_school_days: false } ],
    payer_split_by: "amount", payers: [ { client_id: sss.id, share_value: 1200 }, { client_id: bedok.id, share_value: 800 } ],
    vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
    stops_attributes: [
      { position: 0, name: "St. Stephen's School", use: "pu", scheduled_time: "13:40", school_client_id: sss.id,
        lat: 1.3210, lng: 103.9220, address: "20 Siglap View, Singapore 455789",
        students_attributes: [ { name: "Ethan Tan", class_name: "P4", school_client_id: sss.id }, { name: "Ryan Lee", class_name: "P2", school_client_id: sss.id } ] },
      { position: 1, name: "Bedok Green Primary School", use: "pu", scheduled_time: "13:55", school_client_id: bedok.id,
        lat: 1.3226, lng: 103.9405, address: "1 Bedok South Avenue 2, Singapore 469317",
        students_attributes: [ { name: "Nur Aisyah", class_name: "P3", school_client_id: bedok.id } ] },
      { position: 2, name: "Bedok Interchange", use: "do", scheduled_time: "14:35", lat: 1.3247, lng: 103.9300,
        address: "207 New Upper Changi Road, Singapore 460207" }
    ]
  })
end
