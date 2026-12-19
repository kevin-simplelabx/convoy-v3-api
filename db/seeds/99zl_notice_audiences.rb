# V5-B3 Notices: audience by trip type (SimpleDrive). A School Run notice to the Parents on the Name List and the Main
# Contractor by SMS (recorded only; in force now, so the send rows show with phone counts), and a notice on Rachel Tan's
# booked trip to the Trip Contact and the Passengers (Rachel gets a `trip_notice` in the Convoy App inbox). The School Bus
# notice to parents + students is in 99h. Safe to run twice.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")

  school_run = Trip.kept.find_by(label: "seed-school-run")
  text = "Road works on Bedok North Ave 3 this week: pick-ups may be up to 10 minutes late."
  if school_run && !Notice.exists?(message: text)
    Notices::Save.call(notice: Notice.new, user: ops, start: "now", period_minutes: 5 * 24 * 60,
                       attributes: { trip_id: school_run.id, audiences: %w[parents client], channels: %w[sms], message: text })
  end

  rachel = AppIdentity.find_by(kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9188 2045"))&.app_account
  booked = rachel && Trip.kept.where(kind: %w[ad_hoc airport_transfer disposal])
                         .joins(booking_trip: :booking).where(bookings: { created_by_app_account_id: rachel.id }).order(:starts_on).last
  text = "Your driver will wait at the hotel's main lobby drop-off point. Please be ready 5 minutes early."
  if booked && !Notice.exists?(message: text)
    Notices::Save.call(notice: Notice.new, user: ops, start: "now", period_minutes: 2 * 24 * 60,
                       attributes: { trip_id: booked.id, audiences: %w[contact riders], channels: %w[banner push], message: text })
  end
end
