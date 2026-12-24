# Booking emails (Bookings::Emails), sent as "<company> via Convoy": E9 update, E10 approval, E14 cancellation update to
# the customer, E15 cancellation notice to the company's booking staff. Amounts include GST when the company charges it.
class BookingMailer < ApplicationMailer
  # E9: status received | confirmed | changed | cancelled, about one trip.
  def update(booking, trip, status, email, name, reason: nil)
    @name = name
    @company = booking.company.decorate.display_name
    @booking_ref = booking.number
    @status = status
    @reason = reason
    trip_fields(trip)
    @vehicle_type = trip.vehicles.map { "#{"#{it.count} x " if it.count > 1}#{it.vehicle_type.name}" }.join(", ")
    @price = MailFormat.money(Cancellations.incl(trip.estimate_amount, Cancellations::Gst.current)) if trip.estimate_amount.to_d.positive?
    @booking_url = Bookings::Emails.booking_url(booking)
    designed_mail to: email, company: booking.company
  end

  # E10: Approve / Decline open the booking in the Client Portal (sign-in needed; Decline asks for the reason there).
  def approval(booking, approver)
    trip = booking.trips.min_by { [ it.date, it.start_time ] }
    @approver_name = approver.name
    @requested_by = booking.created_by_client_user&.name || booking.coordinator_name
    @booking_ref = booking.number
    trip_fields(trip)
    @price = MailFormat.money(Cancellations.incl(booking.estimate_amount, Cancellations::Gst.current))
    @approve_url = WebLinks.url(:portal, "/bookings/#{booking.id}", action: "approve")
    @decline_url = WebLinks.url(:portal, "/bookings/#{booking.id}", action: "decline")
    designed_mail to: approver.email, company: booking.company
  end

  # E14: a cancellation request or a cancellation done (BookingCancellation), to the person who booked.
  def cancellation_update(row, email, name)
    booking = row.booking
    @name = name
    @company = booking.company.decorate.display_name
    cancellation_fields(row)
    @scope = row.scope
    @day = MailFormat.date(row.booking_day&.date) if row.scope == "day"
    @cancelled_by = "#{@company}, at your request" if row.source == "os" && row.request_id.nil?
    @fee_type = row.kind == "request" ? "policy" : row.fee_type
    @policy_fee = MailFormat.money(row.policy_fee) if %w[reduced waived].include?(@fee_type)
    if row.done? && row.billing && row.billing != "none"
      @billing = row.billing
      @paid_amount = MailFormat.money(row.paid_amount)
      @refund_amount = MailFormat.money(row.refund_amount)
      @amount_due = MailFormat.money(row.due_amount)
      @invoice_no = row.documents.find { it.kind == "invoice" }&.number
      @bill_to = row.bill_to_name
    end
    designed_mail to: email, company: booking.company
  end

  # E15: the customer asked to cancel confirmed trips (requested) or cancelled trips not confirmed yet (cancelled).
  def cancellation_notice(row, user)
    @client = row.booking.client.name
    @requested_by = row.requested_by_name
    @booking_url = WebLinks.url(:os, "/bookings/#{row.booking_id}")
    cancellation_fields(row)
    designed_mail to: user.email, company: row.booking.company
  end

  # E16 (V7-E2, interim design): a copy of a Public Booking Form request to the person who sent it. Prices are the
  # estimate as the page showed it (rate card amounts), only when the form shows the estimate.
  def public_request(booking)
    company = booking.company.decorate.display_name
    show = PublicBookingForm.find_by(company_id: booking.company_id)&.show_estimate
    trips = booking.trips.includes(:day, :points, vehicles: :vehicle_type).sort_by { [ it.date, it.start_time, it.position ] }
    priced = trips.select { show && it.estimate_amount.to_d.positive? }
    @name = booking.coordinator_name
    @company = company
    @booking_ref = booking.number
    @trips = trips.map { public_trip(it, priced.include?(it)) }
    @estimate = (MailFormat.money(priced.sum(&:estimate_amount)) if priced.any?)
    @price_note = if priced.any? then "#{'Not every trip has a price yet. ' if priced.size < trips.size}This is an estimate. #{company} confirms the final price before the trip."
    else "#{company} confirms the price when they reply."
    end
    designed_mail to: booking.coordinator_email, company: booking.company
  end

  private

  def public_trip(trip, priced)
    points = trip.out_points
    route = [ points.first&.name, (points.last&.name unless trip.disposal?) ].compact.join(" to ")
    route = "#{route} (#{trip.hours.to_d.to_s('F').delete_suffix('.0')} hours)" if trip.disposal?
    { trip_date: MailFormat.date(trip.date), pickup_time: [ Clock.hm(trip.start_time), ("back #{Clock.hm(trip.return_time)}" if trip.two_way?) ].compact.join(", "),
      route:, vehicles: trip.vehicles.map { "#{it.count} x #{it.vehicle_type.name}" }.join(", "),
      price: (MailFormat.money(trip.estimate_amount) if priced).to_s }
  end

  def trip_fields(trip)
    points = trip.out_points
    @trip_date = MailFormat.date(trip.date)
    @pickup_time = Clock.hm(trip.start_time)
    @pickup = points.first&.name
    @dropoff = (points.last&.name unless trip.disposal?)
  end

  def cancellation_fields(row)
    @booking_ref = row.booking.number
    @status = row.kind == "request" ? "requested" : "cancelled"
    @trips = row.items.sort_by { [ it.trip_date, it.start_time ] }.map do |i|
      { trip_date: MailFormat.date(i.trip_date), pickup_time: Clock.hm(i.start_time), pickup: i.pickup, dropoff: i.dropoff,
        fee: MailFormat.money(i.policy_fee), rule: i.confirmed ? i.tier_text : "Not confirmed yet" }
    end
    @fee_total = MailFormat.money(row.kind == "request" ? row.policy_fee : row.fee.to_d)
    @gst = row.gst_on? ? "yes" : nil
    @booking_url ||= Bookings::Emails.booking_url(row.booking)
  end
end
