# Preview at /rails/mailers (development), on the seeded SimpleDrive data.
class BookingMailerPreview < ActionMailer::Preview
  def update_confirmed
    SeededPreview.with do
      booking = Booking.where(source: "portal").first!
      BookingMailer.update(booking, booking.trips.first, "confirmed", "mo@google.com", "Mei Lin Ong")
    end
  end

  def approval = SeededPreview.with { b = Booking.where(source: "portal").first!; BookingMailer.approval(b, b.client.users.first!) }
  def cancellation_update = SeededPreview.with { BookingMailer.cancellation_update(BookingCancellation.last!, "mo@google.com", "Mei Lin Ong") }
  def cancellation_notice = SeededPreview.with { BookingMailer.cancellation_notice(BookingCancellation.last!, User.find_by!(email: "ops@simpledrive.sg")) }
  def public_request = SeededPreview.with { BookingMailer.public_request(Booking.from_public.find_by!(coordinator_email: "lena.tan@example.com")) }
end
