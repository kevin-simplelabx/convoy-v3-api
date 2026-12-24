# V7-G1: Bill To + Commission. Eastern Coaches (transport-company client) gets its own Managed Operator record, linked
# through clients.operator_id, so its commission can be paid. A weekday trip we run for Eastern Coaches serving F&N Foods
# (already a Managed Client) bills F&N Foods directly and pays Eastern Coaches 10% commission: its past runs give
# commission lines ready in Operator Payments, later ones "Not run yet". Safe to run twice (found by name / label).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  eastern = Client.kept.find_by!(name: "Eastern Coaches")
  fn = eastern.end_customers.find_by!(name: "F&N Foods")

  operator = Operator.find_or_initialize_by(name: "Eastern Coaches", kind: :managed)
  operator.update!(contact_name: "Mr Goh", phone: "+65 6345 6789", email: "ops@easterncoaches.sg", uen: "199803456W",
                   payment_method: :paynow, paynow_uen: "199803456W") if operator.new_record?
  eastern.update!(operator:) if eastern.operator_id.nil?

  next if Trip.kept.exists?(label: "seed-bill-to-commission")

  Trips::Save.call(trip: Trip.new(label: "seed-bill-to-commission"), user: admin, attributes: {
    kind: "ad_hoc", client_id: eastern.id, subcontracted: true, client_end_customer_id: fn.id, bill_to: "end_customer",
    commission_kind: "percent", commission_value: 10, title: "F&N Pasir Panjang Staff Run",
    starts_on: Date.current.beginning_of_month.prev_month, days: [ 1, 2, 3, 4, 5 ], end_mode: "never",
    start_time: "07:30", end_time: "08:15", pax: 20, price: 180,
    vehicle_requirements_attributes: [ { vehicle_type_id: VehicleType.find_by!(key: "van").id, count: 1 } ],
    stops_attributes: [
      { position: 0, name: "Haw Par Villa MRT", use: "pu", lat: 1.2830, lng: 103.7819, address: "262 Pasir Panjang Road, Singapore 118628" },
      { position: 1, name: "F&N Foods Pasir Panjang", use: "do", lat: 1.2803, lng: 103.7870, address: "214 Pasir Panjang Road, Singapore 117589" }
    ]
  })
end
