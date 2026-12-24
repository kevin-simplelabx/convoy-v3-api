# V8-B3: Convoy App › Bookings › Add a Booking. David Tan (+65 9177 3301, OTP 123456) added Tan Wei Ming's public booking
# (99zzg, PO LINK-8842) by its Booking ID: it shows in his Personal account of SimpleDrive with linked: true. To try
# adding it from another account (Rachel Tan +65 9188 2045): key in its code, then the last 4 digits 8842.
# Codes: `Booking.find_by(po_number: "LINK-8842").code`. Safe to run twice.
david = AppAccount.joins(:identities).find_by(app_identities: { kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9177 3301") })
with_company("SD") do
  booking = Booking.find_by(po_number: "LINK-8842")
  next unless david && booking

  AppBookingLink.find_or_create_by!(app_account: david, booking:)
end
