# School Bus Bay (C5) for St. Stephen's School: name, Street View link, where to wait and two photos (the fleet sample
# pictures stand in), saved by SimpleDrive Ops through Schools::BusBay. Other schools stay "Not set yet". Idempotent.
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  school = School.find_by!(name: "St. Stephen's School")
  next if school.bus_bay&.set?

  bay = Schools::BusBay.new(school:, actor: admin)
  bay.save(name: "St. Stephen's School bus bay", street_view_url: "https://maps.app.goo.gl/sss-bus-bay",
           where_to_wait: "At the bus bay by the main gate on Jalan Bilal. Wait with your teacher until the bus crew calls your route.")
  [ 1, 2 ].each { bay.add_photo(SeedFiles.open("fleet", "bus-#{it}.png")) }
end
puts "School Bus Bay: #{ActsAsTenant.without_tenant { SchoolBusBay.count }} set"
