# V4-B3: Partner Apps (platform list), contacts for SimpleDrive's clients and the main contractor's customers, one customer
# site, and the partner app on the trips that need the main contractor's app. Safe to run twice (rows found by name).
[
  [ "Eastern Coaches Driver", "sg.easterncoaches.driver", "1590012345", "easterndriver://" ],
  [ "TransitLink Partner", "com.transitlink.partner", "1488877665", nil ],
  [ "Harbour Rides Driver", "com.harbourrides.driver", nil, nil ]
].each do |name, android, ios, scheme|
  PartnerApp.find_or_create_by!(name:) { |a| a.assign_attributes(android_package: android, ios_app_id: ios, ios_url_scheme: scheme) }
end

with_company("SD") do
  contacts = {
    "Google Asia Pacific" => [ [ "Priya Raman", "Transport lead", "+65 6521 8000", "transport@google.com" ],
                               [ "Marcus Lee", "Workplace coordinator", "+65 9123 7788", "marcus.lee@google.com" ] ],
    "DBS Bank" => [ [ "Daniel Ng", "Facilities manager", "+65 6878 8888", "facilities@dbs.com" ] ],
    "Marina Bay Sands" => [ [ "Rebecca Chua", "Events", "+65 6688 8888", "events@marinabaysands.com" ] ]
  }
  contacts.each do |client_name, rows|
    client = Client.kept.find_by(name: client_name) or next
    rows.each { |name, role, phone, email| client.contacts.find_or_create_by!(name:) { |c| c.assign_attributes(role:, phone:, email:) } }
  end

  eastern = Client.kept.find_by(name: "Eastern Coaches")
  if eastern
    eastern.contacts.find_or_create_by!(name: "Mr Goh") { |c| c.assign_attributes(role: "Main contractor contact", phone: "+65 6345 6789", email: "ops@easterncoaches.sg") }
    mapletree = eastern.end_customers.find_by(name: "Mapletree Investments")
    if mapletree
      mapletree.end_customer_contacts.find_or_create_by!(name: "Grace Tay", client: eastern) { |c| c.assign_attributes(role: "Facilities", phone: "+65 6377 6111", email: "grace.tay@mapletree.com.sg") }
      eastern.sites.find_or_create_by!(name: "Mapletree Business City") { |s| s.assign_attributes(client_end_customer: mapletree, address: "10 Pasir Panjang Road, Singapore 117438", lat: 1.2747, lng: 103.7993) }
    end
    app = PartnerApp.find_by!(name: "Eastern Coaches Driver")
    # V5-F2: the NYP trip uses the contractor's own app typed on the trip (no listed Partner App); the other trips use the listed one.
    Trip.kept.where(client: eastern, require_contractor_app: true, subcontracted: true, label: "seed-driver-contractor", contractor_app_name: nil)
        .update_all(partner_app_id: nil, contractor_app_name: "Eastern Coaches Driver", contractor_app_android: "sg.easterncoaches.driver", contractor_app_ios: "1590012345")
    Trip.kept.where(client: eastern, require_contractor_app: true, partner_app_id: nil, contractor_app_name: nil).update_all(partner_app_id: app.id) # no run field depends on it: nothing to sync
  end
end
