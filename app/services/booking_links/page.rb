# What the public booking link shows (V8-B2; prototype Booking Status.dc.html + logic/bk-link.js). Inside the booking's
# company (tenant + time zone).
#   booker (GET /public/bookings/:code): state, company contact, the booker (name, organisation, masked email), each trip
#     by day, the buses, the changes to accept, the price, the cancellation policy and log, the cancel choices, the lock.
#   view only (GET /public/view/:view_code): state, the trips and the buses; no price, Booking ID, booker, cancel, changes
#     or company contact.
# Never: a mobile number (the booker's, the contact's or the driver's), the client's approval steps, the office's notes.
# Buses (plate, seats, driver's first name, tracking link when one was shared) only from 24 hours before the pick-up.
module BookingLinks
  class Page
    INCLUDES = [ :company, :client, :created_by_app_account, { created_by_client_user: :app_account }, :payments,
                 { cancellations: %i[items booking_trip booking_day] }, { cancellation_policy: :tiers },
                 { days: { trips: [ :day, :points, :changes_made, { vehicles: :vehicle_type } ] } },
                 { trips: [ :day, :points, :scheduler_trips ] } ].freeze
    BUS_OPEN_BEFORE = 24.hours
    TRIP_STATUS = { "pending" => "checking", "awaiting_client" => "checking", "awaiting_ack" => "changed", "approved" => "confirmed",
                    "rejected" => "declined", "cancelled" => "cancelled" }.freeze

    # The last day of the booking (trips moved to another day in Edit Booking move it too); the link works until it ends.
    def self.last_day(booking) = booking.days.map(&:date).max
    def self.over?(booking, today = Date.current) = (last = last_day(booking)).nil? || today > last

    def initialize(booking, view_only:, now: Time.current)
      @b = booking
      @view = view_only
      @now = now
      @today = now.to_date
      @gst = Cancellations::Gst.current
      @company = booking.company
      @runs = Bookings::Cancel.runs(booking, now)
    end

    def to_h
      base = { view_only: @view, state:, step:, last_day: self.class.last_day(@b), company: company_json, days: days_json }
      return base.merge(view_url: @b.view_url) if @view

      base.merge(
        code: @b.code, booking_url: @b.booking_url, view_url: @b.view_url, number: @b.number, po_number: @b.po_number.presence,
        booker: { name: @b.coordinator_name, organisation: @b.coordinator_org.presence, email: mask(booker_email) },
        price: price_json, cancellation_fee: cancellation_fee, payment: payment_json,
        changes: changes_json, can_accept: changes_json.any?,
        policy: Cancellations::Policy.as_json(Cancellations::Policy.for_booking(@b), gst: @gst.on?).slice(:text, :tiers),
        cancellations: cancellations_json, cancel: cancel_json,
        check: { last4_needed: true, contact_company: Guard.last4(@b).nil?, locked: Guard.locked?(@b, @now),
                 locked_until: (@b.link_locked_until if Guard.locked?(@b, @now)), tries_left: Guard.tries_left(@b) }
      )
    end

    # received | part | confirmed | changed | declined | cxreq | cancelled | done (bk-link.js stateOf).
    def state
      @state ||= begin
        trips = @b.trips.to_a
        live = trips.reject { it.cancelled? || it.rejected? }
        if live.empty? then trips.any?(&:cancelled?) ? "cancelled" : "declined"
        elsif @b.cancellations.any?(&:open?) then "cxreq"
        elsif trips.any?(&:awaiting_ack?) then "changed"
        elsif live.all?(&:approved?) then live.all? { it.date < @today } ? "done" : "confirmed"
        else live.any?(&:approved?) ? "part" : "received"
        end
      end
    end

    private

    # The four steps Requested, Confirmed, Bus Details, Completed: how many are done.
    def step
      return 4 if state == "done"
      return 1 unless state == "confirmed"

      bus_shown? ? 3 : 2
    end

    def bus_shown? = @b.trips.select(&:approved?).any? { buses(it).any? }

    def company_json
      name = @company.decorate.display_name
      out = { name:, initials: name.scan(/[A-Z]/).first(2).join.presence || name[0].to_s.upcase, logo: @company.decorate.logo_info,
              time_format: @company.time_format }
      return out if @view

      out.merge(phone: PhoneNormalizer.display(@company.ops_phone).presence, email: @company.ops_email.presence)
    end

    def booker_email
      @b.coordinator_email.presence || @b.created_by_client_user&.email ||
        @b.created_by_app_account&.identities&.find(&:email?)&.value
    end

    # j***@domain (bk-link.js maskMail).
    def mask(email)
      local, domain = email.to_s.split("@", 2)
      local.present? && domain.present? ? "#{local[0]}***@#{domain}" : nil
    end

    def days_json
      @b.days.map do |d|
        { date: d.date, today: d.date == @today, tomorrow: d.date == @today + 1, trips: d.trips.sort_by(&:position).map { trip_json(it) } }
      end
    end

    def trip_json(t)
      requested = !@view && Bookings::Cancel.requested_ids(@b).include?(t.id)
      out = { id: t.id, kind: t.kind, kind_label: t.kind_name, start_time: t.start_time_hm, return_time: t.return_time_hm, hours: t.hours,
              pax: t.pax, vehicles_text: t.vehicles.map { "#{it.count} × #{it.vehicle_type.name}" }.join(", "),
              flight_number: t.flight_number, terminal: t.terminal, airport_direction: t.airport_direction, contact_name: t.contact_name.presence,
              status: requested ? "cancel_requested" : TRIP_STATUS.fetch(t.status, "checking"),
              live: t.approved? && t.date == @today && @runs.live?(t),
              points: t.out_points.map { point_json(it) },
              back_points: (t.two_way? && t.own_way_back? ? t.back_points.map { point_json(it) } : nil) }
      out.merge!(bus_json(t))
      return out if @view

      out.merge(price: (trip_price(t) if show_price?), rejection_reason: (t.rejection_reason if t.rejected?),
                cancellation: Bookings::CancellationView.trip(@b, t), note: t.note.presence)
    end

    def point_json(p) = { name: p.name, address: p.address, lat: p.lat&.to_f, lng: p.lng&.to_f, note: p.note.presence }

    # Buses of a confirmed trip from 24 hours before its pick-up: plate, seats, the driver's first name (never the phone),
    # the new pick-up time when the run was moved for this day, the tracking link token when one was shared for the run.
    def bus_json(t)
      list = buses(t)
      run = list.first&.dig(:run)
      new_time = run && run.starts_at.in_time_zone.strftime("%H:%M")
      { bus_open_at: bus_open_at(t), buses: list.map { it.except(:run) }, new_time: (new_time if new_time && new_time != t.start_time_hm),
        tracking_token: list.lazy.filter_map { tracking_token(it[:run]) }.first }
    end

    def bus_open_at(t) = t.date.in_time_zone + t.start_time.to_i.minutes - BUS_OPEN_BEFORE

    def buses(t)
      @buses ||= {}
      @buses[t.id] ||= if t.approved? && @now >= bus_open_at(t)
        @runs.out(t).reject(&:cancelled?).select(&:vehicle).uniq(&:vehicle_id).map do |o|
          info = o.decorate.customer_driver_info
          { plate: o.vehicle.plate, seats: o.vehicle.seats, driver_first_name: info && info[:name].to_s.split.first, run: o }
        end
      else
        []
      end
    end

    def tracking_token(run)
      TrackingLink.scope_run.open_at(@now)
                  .find_by(trip_id: run.trip_id, run_date: run.date, trip_run_id: run.trip_run_id, slot_no: run.slot_no)&.token
    end

    def open_trips = @b.trips.reject { it.cancelled? || it.rejected? }

    # A public request shows prices only when the form shows its estimate.
    def show_price?
      return @show_price if defined?(@show_price)

      @show_price = !@b.from_public? || PublicBookingForm.find_by(company_id: @b.company_id)&.show_estimate != false
    end

    # Price incl. GST: the confirmed price (the runs' client price) once confirmed, else the estimate.
    def trip_price(t)
      amount = (t.approved? && @runs.price(t)) || t.estimate_amount
      Cancellations.incl(amount.to_d, @gst)
    end

    def price_json
      total = open_trips.sum(0.to_d) { trip_price(it) }
      return nil unless show_price? && total.positive?

      estimated = %w[received part changed].include?(state)
      { amount: total.round(2), estimated:, gst_on: @gst.on?, distance_note: (Bookings::Estimate::DISTANCE_NOTE if estimated && distance_unknown?) }
    end

    # V8-B5 ", plus distance": the card that priced the booking charges by distance and a trip still waiting has no km.
    def distance_unknown?
      card = @b.client_id ? RateCard.for_client(@b.client) : PublicBookingForm.find_by(company_id: @b.company_id)&.card
      card&.distance_pricing? && open_trips.any? { !it.approved? && !it.disposal? && it.distance_km.blank? }
    end

    def cancellation_fee
      fee = @b.cancellations.select(&:is_cancellation?).sum(0.to_d) { it.fee.to_d }
      fee.positive? ? fee.round(2) : nil
    end

    # Payment line (bookings with a client; a public request is not billed yet).
    def payment_json
      return nil if @b.client.nil? || @b.from_public?

      badge = BookingPayments::View.badge(BookingPayments::Loader.one(@b, today: @today))
      badge.slice(:key, :label)
    end

    # Trips changed by the company, waiting for Accept Changes: the latest change's lines.
    def changes_json
      @changes_json ||= @b.trips.select(&:awaiting_ack?).sort_by { [ it.date, it.start_time ] }.map do |t|
        { booking_trip_id: t.id, date: t.date, start_time: t.start_time_hm, items: Bookings::TripSummary.shown(t.changes_made.max_by(&:created_at)&.items) }
      end
    end

    def cancellations_json
      company = @company.decorate.display_name
      Bookings::CancellationView.booking(@b, internal: false, gst: @gst, company:)[:log]
                                .select { it[:kind] == "cancellation" || it[:status] == "open" }
                                .map { it.slice(:id, :kind, :status, :scope, :requested_at, :cancelled_at, :fee, :policy_fee, :summary, :items) }
    end

    # The cancel dialog (Whole Booking, One Day, One Trip), the same rules as the Client Portal; a public request with no
    # client yet can be cancelled here (free: nothing can be confirmed without a client).
    def cancel_json
      choices = Bookings::Cancel.choices(@b, now: @now, runs: @runs, link: true)
      return { can_cancel: false, kinds: [], choices: [] } if choices.empty?

      policy = Cancellations::Policy.for_booking(@b)
      list = choices.map { choice_json(it, policy) }
      kinds = [ { key: "booking", label: "All Trips" } ]
      kinds << { key: "day", label: "One Day" } if list.count { it[:scope] == "day" } > 1
      kinds << { key: "trip", label: "One Trip" } if list.count { it[:scope] == "trip" } > 1
      { can_cancel: true, kinds:, choices: list, reasons: BookingCancellation::REASONS }
    end

    def choice_json(c, policy)
      items = Bookings::Cancel.items(@b, c.trips, at: @now, policy:, gst: @gst)
      conf = items.select(&:confirmed)
      { key: c.key, scope: c.scope, label: choice_label(c), total_fee: conf.sum(0.to_d, &:fee), request: conf.any?,
        action: conf.any? ? "Send Cancellation Request" : "Cancel Now",
        rows: items.map { { booking_trip_id: it.trip.id, date: it.trip.date, start_time: it.trip.start_time_hm, label: it.trip.kind_name,
                            tier: it.confirmed ? it.text : "Not confirmed yet", fee: it.fee } } }
    end

    def choice_label(c)
      case c.scope
      when "day" then c.day.date.strftime("%a %-d %b")
      when "trip" then "#{c.trip.date.strftime('%a %-d %b')} #{TimeText.hm(c.trip.start_time)} | #{c.trip.kind_name}"
      else "All Trips"
      end
    end
  end
end
