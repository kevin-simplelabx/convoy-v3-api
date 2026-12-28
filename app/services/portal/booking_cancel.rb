# Client Portal › a booking's cancellations (V3 F1; prototype Client Portal CXV): the policy box, who may cancel (the
# booker, Super Admins, Admins, the Site Super Admins / Site Admins of its site), the cancel dialog (Whole Booking, One
# Day, One Trip: each trip with its tier and fee, the total incl. GST, what will happen, Cancel Now or Send Cancellation
# Request), the confirmed cancellations (final fee, "reduced from", "waived by", refund / due / next invoice; never the
# office's reason) and the line under each trip ("Under way. To cancel, call [company] on [phone]").
module Portal
  class BookingCancel
    def initialize(booking, viewer, now: Time.current)
      @b = booking
      @viewer = viewer
      @now = now
      @gst = Cancellations::Gst.current
      @company = booking.company.decorate.display_name
    end

    def may? = @viewer.may_cancel?(@b)
    def runs = @runs ||= Bookings::Cancel.runs(@b, @now)
    def choices = @choices ||= may? ? Bookings::Cancel.choices(@b, now: @now, runs:) : []

    # The detail's Cancellation Policy box.
    def box
      view = Bookings::CancellationView.booking(@b, internal: false, gst: @gst, company: @company)
      waiting = @b.cancellations.select(&:open?).sum { it.items.size }
      { policy_text: view[:policy][:text], policy_copied: view[:policy][:copied], can_cancel: choices.any?,
        request_text: waiting.positive? ? "Cancellation requested, waiting for #{@company} to confirm (#{waiting == 1 ? '1 trip' : "#{waiting} trips"})." : nil,
        log: view[:log].select { it[:kind] == "cancellation" || it[:status] == "open" } }
    end

    # The line under a trip and whether it has Cancel Trip.
    def trip(t)
      line = Bookings::CancellationView.trip(@b, t)
      state = Bookings::Cancel.state(@b, t, @now, runs) if t.approved?
      text = line&.dig(:text)&.sub(/\ACancellation requested by [^.]+\./, "Cancellation requested, waiting for #{@company}.")
      text = "Under way. To cancel, call #{@company}#{" on #{PhoneNormalizer.display(@b.company.ops_phone)}" if @b.company.ops_phone.present?}" if text.nil? && state == "live"
      { status: line&.dig(:status) || (state == "live" ? "live" : nil), text:, can_cancel: choices.any? { it.key == "trip-#{t.id}" } }
    end

    # The dialog: every choice with its trips, fee and what will happen.
    def dialog
      raise ApplicationService::Error.new("Only the person who booked, Admins and the Site Admins of its site can cancel this booking. Ask one of them to cancel it", code: "forbidden") unless may?

      policy = Cancellations::Policy.for_booking(@b)
      list = choices.map { choice_json(it, policy) }
      kinds = [ { key: "booking", label: "Whole Booking" } ]
      kinds << { key: "day", label: "One Day" } if list.count { it[:scope] == "day" } > 1
      kinds << { key: "trip", label: "One Trip" } if list.count { it[:scope] == "trip" } > 1
      { policy_text: policy.text(gst: @gst.on?), gst_on: @gst.on?, kinds:, choices: list }
    end

    private

    def choice_json(c, policy)
      items = Bookings::Cancel.items(@b, c.trips, at: @now, policy:, gst: @gst)
      conf, free = items.partition(&:confirmed)
      total = conf.sum(0.to_d, &:fee)
      what = []
      what << "#{n(free.size, 'trip is', 'trips are')} not confirmed yet: cancelled at once, no fee." if free.any?
      if conf.any?
        what << "#{n(conf.size, 'confirmed trip goes', 'confirmed trips go')} to #{@company} as a request. #{conf.size == 1 ? 'It stays' : 'They stay'} " \
                "booked until #{@company} confirms; the cancellation fee if confirmed is #{money(total)}."
      end
      { key: c.key, scope: c.scope, label: label(c), total_fee: total, fee_text: money(total), what: what.join(" "),
        action: conf.any? ? "Send Cancellation Request" : "Cancel Now",
        rows: items.map { { booking_trip_id: it.trip.id, date: it.trip.date, start_time: it.trip.start_time_hm, label: it.trip.kind_name,
                            tier: it.confirmed ? it.text : "Not confirmed yet: cancels now, free", fee: it.fee } } }
    end

    def label(c)
      case c.scope
      when "day" then c.day.date.strftime("%a %-d %b")
      when "trip" then "#{c.trip.date.strftime('%a %-d %b')} #{TimeText.hm(c.trip.start_time)} | #{c.trip.kind_name}"
      else "Whole Booking"
      end
    end

    def money(x) = "#{Cancellations.money(x)}#{' incl. GST' if @gst.on?}"
    def n(count, one, many) = "#{count} #{count == 1 ? one : many}"
  end
end
