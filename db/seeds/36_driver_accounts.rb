# Convoy Driver app accounts (region Singapore, sign in with the mobile and code 123456). Any seeded driver's mobile also
# works: the first sign-in creates the account. Eric Pang works for SimpleDrive, has an invitation from Island Coaches and
# drove for Comfort Charter Services before (Employment History); his profile is complete and verified with Singpass
# (email eric.pang@gmail.com, verified / Driver123!): a phone he has not used asks for an email code (New device; staging
# shows it as dev_code), and Logged-in Devices lists a second phone (Galaxy A54). Tony Tan drives for Hup Seng (managed)
# on SimpleDrive's trips; his profile is half done (Complete My Profile), no email, so no new-device step.
others = {
  "CCS" => "Comfort Charter Services",
  "ICS" => "Island Coaches"
}.to_h { |code, name| [ code, Company.find_or_create_by!(code:) { |c| c.name = name } ] }

eric_phone = "+6592104100"
with_company("CCS") do
  Driver.find_or_initialize_by(phone: eric_phone).tap do |d|
    d.update!(name: "Eric Pang", status: :past, invited_at: Time.zone.local(2022, 12, 20), responded_at: Time.zone.local(2024, 9, 30),
              joined_at: Time.zone.local(2023, 1, 10), left_at: Time.zone.local(2024, 9, 30))
  end
end
with_company("ICS") do
  company = others["ICS"]
  Driver.find_or_initialize_by(phone: eric_phone).tap do |d|
    d.update!(name: "Eric Pang", status: :pending, invited_at: 2.days.ago.change(hour: 10)) if d.new_record?
    d.record_invite!(kind: :invite, user: nil, message: Drivers::InviteMessage.for(d, company)) unless d.invites.exists?
  end
end

# Every pending connection request (Eric's from Island Coaches, Hafiz, Rajesh…) is re-sent "3 hours ago" on each run, so it
# stays open (48 hours) however often the seed runs. Island Coaches is not verified yet (the card shows Unverified), nor is
# Comfort Charter Services (Employment History); only SimpleDrive is verified.
others["ICS"].update!(ops_email: "dispatch@islandcoaches.sg", ops_phone: "+6567770123", website: "https://islandcoaches.sg")
others["CCS"].update!(ops_email: "ops@comfortcharter.sg", ops_phone: "+6568880456", website: "https://comfortcharter.sg")
ActsAsTenant.without_tenant do
  [ Driver, OperatorDriver ].each do |klass|
    klass.kept.pending.find_each do |d|
      d.update_columns(invited_at: 3.hours.ago, expires_at: 45.hours.from_now) # rubocop:disable Rails/SkipsModelValidations
      DriverApp::ConnectionRequests.sent(d) unless DriverNotification.unscoped.exists?(DriverNotification.member_key(d).merge(kind: "connection_request"))
    end
  end
end

Company.find_by!(code: "SD").tap do |sd|
  sd.update!(verified_at: sd.verified_at || 6.months.ago, website: "https://simpledrive.sg",
             ops_phone: "+6562221100", ops_hours: "Mon–Sat 05:30–20:00", ops_whatsapp: "+6592221100", ops_email: "ops@simpledrive.sg",
             depot_address: "12 Tuas Avenue 8, Singapore 639226 (office at the wash bay)")
  with_company("SD") do
    [ [ "Depot map", "https://simpledrive.sg/depot", "Bays and the wash bay" ], [ "Leave application form", "https://forms.gle/simpledrive-leave", "Google Form" ],
      [ "Incident report form", "https://forms.gle/simpledrive-incident", "Google Form" ] ].each_with_index do |(title, url, note), i|
      sd.links.find_or_create_by!(title:) { |l| l.assign_attributes(url:, note:, position: i) }
    end
  end
end

profiles = {
  eric_phone => {
    name: "Eric Pang", preferred_name: "Ric", date_of_birth: Date.new(1979, 6, 21), nationality: "Singaporean", residential_status: "Citizen",
    id_number: "S7912345D", address: "Blk 120 Jurong West St 52 #03-150", postal_code: "640120", photo: "drv-2.png",
    email: "eric.pang@gmail.com", singpass: %w[name id_number date_of_birth nationality residential_status address postal_code],
    licences: [ { kind: "dl", classes: "Class 3, 4", number: "S7912345D", issued_on: Date.new(2004, 3, 2), expires_on: Date.new(2039, 6, 21), captured: true },
                { kind: "vl", classes: "BDVL", number: "BD107919", expires_on: Date.current + 60, captured: true } ]
  },
  "+6595807810" => {
    name: "Tony Tan", time_format: "24", date_of_birth: Date.new(1985, 2, 9), nationality: "Malaysian", residential_status: "Permanent Resident",
    licences: [ { kind: "dl", classes: "Class 3", expires_on: Date.current + 20 } ]
  }
}
profiles.each do |phone, p|
  account = DriverAccount.for_phone!(phone)
  account.assign_attributes(p.slice(:name, :preferred_name, :date_of_birth, :nationality, :residential_status, :id_number, :address, :postal_code, :email, :time_format))
  account.phone_verified_at ||= 1.month.ago
  account.country ||= "SG"
  account.email_verified_at ||= 2.weeks.ago if p[:email]
  account.photo = SeedFiles.open("fleet", p[:photo]) if p[:photo] && account.photo.blank?
  if p[:email] && !account.password_set?
    account.assign_attributes(password: "Driver123!", password_confirmation: "Driver123!", password_set_at: 2.weeks.ago)
  end
  account.assign_attributes(singpass_verified_at: account.singpass_verified_at || 1.month.ago, singpass_fields: p[:singpass]) if p[:singpass]
  account.save!
  p[:licences].each do |l|
    licence = account.licences.find_or_initialize_by(kind: l[:kind])
    licence.update!(l.except(:captured))
    next if !l[:captured] || licence.captured?

    # Captured through the app (physical card: both sides; the pictures are samples).
    licence.update!(card_version: "physical", captured_at: 2.weeks.ago,
                    card_front: SeedFiles.open("licences", "lic-#{l[:kind]}-front.png"), card_back: SeedFiles.open("licences", "lic-#{l[:kind]}-back.png"))
  end
  account.link_memberships!
  ActsAsTenant.without_tenant { account.add_welcome unless DriverNotification.unscoped.exists?(driver_account_id: account.id, kind: "welcome") }
  DriverApp::ShareProfile.call(account: account.reload)
end

# Eric's other phone, signed in 3 days ago (Logged-in Devices; Log Out of All Other Devices ends it). Nobody holds its
# token: the row only fills the list. Remade when a seed finds it signed out or expired.
eric = DriverAccount.find_by!(phone: eric_phone)
galaxy = eric.phones.find_or_create_by!(device_digest: DriverPhone.digest("seed-eric-galaxy-a54")) do |ph|
  ph.assign_attributes(name: "Galaxy A54", platform: "android", country: "SG", last_signed_in_at: 3.days.ago)
end
unless eric.jwts.live.exists?(driver_phone: galaxy)
  eric.jwts.create!(jti: "seed-eric-galaxy-#{SecureRandom.hex(4)}", exp: 27.days.from_now, driver_phone: galaxy, name: "Galaxy A54",
                    sign_in_method: "code", country: "SG", created_at: 3.days.ago, last_used_at: 3.days.ago)
end

# A driver who asked to delete the account 5 days ago (Delete Account): disconnected from every company, signed out.
# Signing in again (+65 9100 4455, code 123456) cancels it with the notice "Deletion cancelled"; after 30 days the
# purge job removes the account.
leaving = DriverAccount.for_phone!("+6591004455")
leaving.update!(name: "Raj Kumar", country: "SG", phone_verified_at: 1.month.ago, deletion_requested_at: leaving.deletion_requested_at || 5.days.ago)
