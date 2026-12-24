# V7-H1: a hired bus added before its company was known (Assign External Vehicle), with a pay line waiting on it: it
# can't go into a payment batch until the company is named. Safe to run twice (found by plate).
with_company("SD") do
  bus = Vehicle.kept.find_by(plate: "PD3321K") || ExternalVehicles::Create.call(
    params: { plate: "PD3321K", seats: 23, make: "Toyota", model: "Coaster", driver_name: "Goh Wei Ming", driver_phone: "+65 8123 4567", company: { name: "" } },
    company: ActsAsTenant.current_tenant
  )
  # Once named in the app the line has moved with the bus, so it is only made while the company is not known.
  if bus.operator&.name_unknown?
    OperatorPayItem.find_or_create_by!(operator: bus.operator, description: "Waiting time at Changi T3") do |item|
      item.item_on = Date.current.yesterday
      item.amount = 40
    end
  end
end
