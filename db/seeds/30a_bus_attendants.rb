# V8-D1 Bus Attendants (SimpleDrive): Mdm Rosnah (own) with usual pick-up / drop-off points (pin, picked place, split
# notes), a licence ending in 40 days and its front / back photos; Mr Chandran's licence has expired; two managed
# attendants: Mdm Siti Aminah works for Hup Seng Coaches (a Managed Operator), Mr Tan Ah Kow for an agency typed by name.
# NRIC files stay off for every company (Flipper `attendant_nric_files` is known, with no gate); Convoy Admin turns it on.
Flipper.add(:attendant_nric_files)

with_company("SD") do
  files = Rails.root.join("db/seeds/files/licences")

  rosnah = Attendant.kept.find_by(name: "Mdm Rosnah")
  if rosnah
    rosnah.update!(email: "rosnah.ahmad@gmail.com") if rosnah.email.nil?
    rosnah.update!(licence_valid_until: Date.current + 40) if rosnah.licence_valid_until.nil?
    rosnah.usual_pickup || rosnah.create_usual_pickup!(
      name: "Blk 139 Tampines St 11", address: "139 Tampines Street 11, Singapore 521139", lat: 1.3459, lng: 103.9441,
      place: { name: "Blk 139 Tampines St 11", lat: 1.3457, lng: 103.9443, address: "139 Tampines Street 11, Singapore 521139" },
      notes_split: false, note: "Waits beside the letterboxes at the void deck"
    )
    rosnah.usual_dropoff || rosnah.create_usual_dropoff!(
      name: "Tampines MRT Exit B", address: "20 Tampines Central 1, Singapore 529538", lat: 1.3543, lng: 103.9452,
      street_view_url: "none", notes_split: true, note: "Stop at the taxi bay", attendant_note: "Walk to Exit B after the last child"
    )
    if rosnah.licence_files.none?
      %w[lic-vl-front.png lic-vl-back.png].each { rosnah.licence_files.create!(file: File.open(files.join(it))) }
    end
  end

  Attendant.kept.find_by(name: "Mr Chandran")&.then { it.update!(licence_valid_until: Date.current - 10) if it.licence_valid_until.nil? }

  hup_seng = Operator.kept.find_by(name: "Hup Seng Coaches", kind: :managed)
  [ { name: "Mdm Siti Aminah", phone: "+65 9111 5566", employer_operator: hup_seng, licence_valid_until: Date.current + 300 },
    { name: "Mr Tan Ah Kow", phone: "+65 9111 6677", employer_name: "CareRide Agency", employer_phone: "+65 6222 3344", email: "tanahkow@careride.sg" } ].each do |attrs|
    next if Attendant.kept.exists?(name: attrs[:name])

    Attendant.create!(attrs.merge(kind: "managed"))
  end
end
