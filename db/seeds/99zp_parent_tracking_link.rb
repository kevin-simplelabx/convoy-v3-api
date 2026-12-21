# V6-D1 School Run Parent Tracking Link (SimpleDrive): one series link on Red Swastika AM 13 (slot 1), shared by the
# owner. The road line is asked from OSRM when OSRM_URL is set (else the page has no line). Safe to run twice.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  trip = Trip.kept.find_by(label: "seed-school-run")
  occ = trip && TripOccurrence.where(trip:, date: Date.current..).visible.order(:date).first
  next unless occ

  link = Trips::ShareParentLink.call(occ, ops)
  puts "  Parent Tracking Link (Red Swastika AM 13): /api/v1/public/tracking/#{link.token}"
end
