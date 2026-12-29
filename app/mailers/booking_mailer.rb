# Booking emails (Bookings::Emails), sent as "<company> via Convoy": E9 update, E10 approval, E14 cancellation update to
# the customer, E15 cancellation notice to the company's booking staff, E17 Bus Details. Amounts include GST when the
# company charges it. Each is logged (BookingEmailDelivery, V8-R4) when queued with `.with(delivery_id:)`.
class BookingMailer < ApplicationMailer
  include BookingEmailTracked

  PRICE_LABELS = { "received" => "Estimate", "confirmed" => "Price" }.freeze
  BUTTONS = { "received" => "View Booking", "confirmed" => "View Booking", "changed" => "Check and Accept", "declined" => "View Booking" }.freeze

  # E9 (V8-B4; words checked word for word against data/emails.js in V9-G1, no difference found): status received |
  # confirmed | changed | declined | cancelled, about the trips the action touched, with the Booking ID. Received /
  # Confirmed / Changed carry the booking links and the Convoy App block; Declined only View Booking; Cancelled
  # neither. was: { "<trip id>" => "08:30" } shows "8:15 AM (was 8:30 AM)" on a change, through TimeText (the
  # company's Time Format, V9-A1).
  def update(booking, trips, status, email, name, reason: nil, was: {})
    @name = name
    @company = booking.company.decorate.display_name
    @booking_id = booking.code
    @status = status
    @reason = reason.presence
    @whole = "yes" if (booking.trips.map(&:id) - trips.map(&:id)).empty?
    @partial = "yes" unless @whole
    label = PRICE_LABELS[status] if show_price?(booking, status)
    gst = Cancellations::Gst.current
    @trips = trips.sort_by { [ it.date, it.start_time.to_i, it.position.to_i ] }.map { booking_trip_row(it, was: was.to_h[it.id.to_s], label:, gst:) }
    @button = BUTTONS[status]
    @booking_url = booking.booking_url if @button
    booking_links(booking, email) unless %w[declined cancelled].include?(status)
    designed_mail to: email, company: booking.company
  end

  # E17 Bus Details (V8-B4; words agreed 28/12/2026, checked word for word against data/emails.js in V9-G1 — no
  # difference, still no MJML template from the design team): the bus and driver of one run, 24 hours before its
  # pick-up or at once when the bus is assigned later. The email shows the driver's phone (the booking page does
  # not). Follow the Bus opens the booking page, which shows the tracking link when one was shared.
  def bus_details(run, email, name)
    trip = run.trip.booking_trip
    booking = trip.booking
    points = run.trip.is_return ? trip.back_points : trip.out_points
    info = run.decorate.customer_driver_info
    @name = name
    @company = booking.company.decorate.display_name
    @plate = run.vehicle&.plate
    @driver = [ info&.dig(:name), PhoneNormalizer.display(info&.dig(:phone)) ].compact_blank.join(", ").presence
    @trip_date = MailFormat.date(run.date)
    @pickup_time = MailFormat.time(run.start_time, booking.company)
    @pickup = points.first&.name
    @dropoff = (points.last&.name unless trip.disposal? || points.size < 2)
    @booking_id = booking.code
    @booking_url = booking.booking_url
    booking_links(booking, email)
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
  # estimate as the page showed it (rate card amounts), only when the form shows the estimate. Not sent since V8-B4
  # (E9 received replaces it); removed after one release (backlog.md).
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

  # The estimate shows on Received unless the Public Booking Form hides it; the price on Confirmed.
  def show_price?(booking, status)
    return false unless PRICE_LABELS.key?(status)

    status != "received" || !booking.from_public? || PublicBookingForm.find_by(company_id: booking.company_id)&.show_estimate != false
  end

  def booking_trip_row(trip, was:, label:, gst:)
    points = trip.out_points
    company = trip.booking.company
    time = MailFormat.time(trip.start_time, company)
    time = "#{time} (was #{MailFormat.time(Clock.minutes(was), company)})" if was.present? && was != trip.start_time_hm
    to = trip.disposal? ? "#{trip.hours.to_d.to_s('F').delete_suffix('.0')} hours" : (points.last&.name if points.size > 1)
    { trip_date: MailFormat.date(trip.date), pickup_time: time, return_time: (MailFormat.time(trip.return_time, company) if trip.two_way?),
      pickup: points.first&.name, dropoff: to, vehicle: trip.vehicles.map { "#{"#{it.count} x " if it.count > 1}#{it.vehicle_type.name}" }.join(", "),
      price_label: (label if label && trip.estimate_amount.to_d.positive?),
      price: (MailFormat.money(Cancellations.incl(trip.estimate_amount, gst)) if label && trip.estimate_amount.to_d.positive?) }
  end

  # The Edit / View-Only links, and the Convoy App block unless an App account already has this email or the booking's
  # mobile (its Add a Booking page opens with the ID filled in).
  def booking_links(booking, email)
    @links = "yes"
    @booking_url = booking.booking_url
    @view_url = booking.view_url
    return if app_user?(booking, email)

    @app_block = "yes"
    @app_url = WebLinks.url(:app, "/bookings/add", code: booking.code)
  end

  def app_user?(booking, email)
    return true if booking.from_app?

    mobile = booking.coordinator_phone.presence && ConvoyApp.normalize(:mobile, booking.coordinator_phone)
    found = AppIdentity.email.where(value: email.to_s.strip.downcase)
    found = found.or(AppIdentity.mobile.where(value: mobile)) if mobile.present?
    found.exists?
  end

  def public_trip(trip, priced)
    points = trip.out_points
    route = [ points.first&.name, (points.last&.name unless trip.disposal?) ].compact.join(" to ")
    route = "#{route} (#{trip.hours.to_d.to_s('F').delete_suffix('.0')} hours)" if trip.disposal?
    { trip_date: MailFormat.date(trip.date), pickup_time: [ MailFormat.time(trip.start_time, trip.booking.company), ("back #{MailFormat.time(trip.return_time, trip.booking.company)}" if trip.two_way?) ].compact.join(", "),
      route:, vehicles: trip.vehicles.map { "#{it.count} x #{it.vehicle_type.name}" }.join(", "),
      price: (MailFormat.money(trip.estimate_amount) if priced).to_s }
  end

  def trip_fields(trip)
    points = trip.out_points
    @trip_date = MailFormat.date(trip.date)
    @pickup_time = MailFormat.time(trip.start_time, trip.booking.company)
    @pickup = points.first&.name
    @dropoff = (points.last&.name unless trip.disposal?)
  end

  def cancellation_fields(row)
    @booking_ref = row.booking.number
    @status = row.kind == "request" ? "requested" : "cancelled"
    @trips = row.items.sort_by { [ it.trip_date, it.start_time ] }.map do |i|
      { trip_date: MailFormat.date(i.trip_date), pickup_time: MailFormat.time(i.start_time, row.booking.company), pickup: i.pickup, dropoff: i.dropoff,
        fee: MailFormat.money(i.policy_fee), rule: i.confirmed ? i.tier_text : "Not confirmed yet" }
    end
    @fee_total = MailFormat.money(row.kind == "request" ? row.policy_fee : row.fee.to_d)
    @gst = row.gst_on? ? "yes" : nil
    @booking_url ||= row.booking.booking_url # the public booking link (V8-B4); E15 sets Convoy OS's
  end
end
