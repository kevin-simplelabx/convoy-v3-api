# V8-D3 School Run bus attendant + standby (SimpleDrive):
# - Red Swastika AM 13 (seed-school-run): the bus picks up Mdm Rosnah at her usual point (Blk 139 Tampines St 11, from
#   her profile) at 06:05, then waits at the Bedok North bus bay (standby, 10 min before the first stop), and drops her
#   off at Tampines MRT Exit B after school (no time entered: "about" = the trip's end + the drive).
# - St. Stephen's + Bedok Green PM 13 (seed-two-schools): Mrs Lee Mei Ling gets on at the first stop and off at the last.
# Safe to run twice (only trips without attendant legs are changed).
with_company("SD") do
  admin = User.find_by!(email: "ops@simpledrive.sg")
  rosnah = Attendant.kept.find_by(name: "Mdm Rosnah")
  lee = Attendant.kept.find_by(name: "Mrs Lee Mei Ling")

  am = Trip.kept.find_by(label: "seed-school-run")
  if am && rosnah && am.attendant_pickup.nil?
    Trips::Save.call(trip: am, user: admin, attributes: {
      before_order: "attendant_first",
      attendant_pickup_attributes: { attendant_id: rosnah.id, at: "else", from_usual: true, time: "06:05" },
      attendant_dropoff_attributes: { attendant_id: rosnah.id, at: "else", from_usual: true },
      standby_attributes: { location: "Bedok North bus bay", lat: 1.3290, lng: 103.9365, minutes: 10, note: "Engine off, wait in the bay" }
    })
  end

  pm = Trip.kept.find_by(label: "seed-two-schools")
  if pm && lee && pm.attendant_pickup.nil?
    Trips::Save.call(trip: pm, user: admin, attributes: {
      attendant_pickup_attributes: { attendant_id: lee.id, at: "stop" },
      attendant_dropoff_attributes: { attendant_id: lee.id, at: "stop" }
    })
  end
end
