# Preview at /rails/mailers (development), on the seeded SimpleDrive data.
class BookingMailerPreview < ActionMailer::Preview
  def update_confirmed
    SeededPreview.with do
      booking = Booking.where(source: "portal").first!
      BookingMailer.update(booking, booking.trips.to_a, "confirmed", "mo@google.com", "Mei Lin Ong")
    end
  end

  def update_declined
    SeededPreview.with do
      booking = Booking.where(source: "portal").first!
      BookingMailer.update(booking, [ booking.trips.first ], "declined", "mo@google.com", "Mei Lin Ong", reason: "No bus is free at that time")
    end
  end

  def bus_details
    SeededPreview.with do
      run = TripOccurrence.joins(:trip).where.not(trips: { booking_trip_id: nil }).where.not(vehicle_id: nil).first!
      BookingMailer.bus_details(run, "lena.tan@example.com", "Lena Tan")
    end
  end

  def approval = SeededPreview.with { b = Booking.where(source: "portal").first!; BookingMailer.approval(b, b.client.users.first!) }
  def cancellation_update = SeededPreview.with { BookingMailer.cancellation_update(BookingCancellation.last!, "mo@google.com", "Mei Lin Ong") }
  def cancellation_notice = SeededPreview.with { BookingMailer.cancellation_notice(BookingCancellation.last!, User.find_by!(email: "ops@simpledrive.sg")) }
  def public_request = SeededPreview.with { BookingMailer.public_request(Booking.from_public.find_by!(coordinator_email: "lena.tan@example.com")) }
end
