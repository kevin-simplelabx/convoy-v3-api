# The estimate on the public booking page (V7-E2, POST /public/booking_forms/:slug/estimate): each trip priced on the
# form's rate card as the booking form prices it (Bookings::Estimate), nothing saved. A trip with a vehicle type the card
# has no price for has no amount: the company confirms the price. Only when the form shows the estimate.
module PublicBookingForms
  class Estimate < ApplicationService
    def initialize(form:, params:)
      @form = form
      @params = params.to_h.deep_symbolize_keys
    end

    # The pricer of the form's card (the picked card while active, else the default card); nil without any card.
    def self.pricer(form)
      card = form.card or return
      RateCards::Pricer.new(RateCard.includes(RateCards::Quote::INCLUDES).find(card.id))
    end

    def call
      raise Error.new("#{company} confirms the price when they reply", code: "estimate_hidden") unless @form.show_estimate

      pricer = self.class.pricer(@form)
      @gst = Cancellations::Gst.current
      types = VehicleType.where(id: Settings.new(@form).vehicle_type_ids).index_by(&:id)
      rows = days.each_with_index.flat_map do |day, di|
        date = parse_date(day[:date])
        Array(day[:trips]).first(Booking::MAX_TRIPS_A_DAY).each_with_index.map { |t, ti| price(t, date, di, ti, pricer, types) }
      end
      summary(rows)
    end

    private

    def days = Array(@params[:days]).first(Booking::MAX_DAYS)

    def price(params, date, day_index, trip_index, pricer, types)
      trip = Bookings::TripBuilder.call(BookingTrip.new, params.slice(*RequestParams::TRIP_FIELDS, :points, :back_points, :vehicles))
      trip.vehicles.each { |v| v.vehicle_type = types[v.vehicle_type_id.to_i] }
      trip.vehicles = trip.vehicles.select { it.vehicle_type && it.count.between?(1, Page::LIMITS[:max_vehicles_a_type]) }
      result = Bookings::Estimate.call(client: nil, trip:, date:, pricer:)
      priced = trip.vehicles.any? && result.without_rate.zero? && result.amount.positive?
      { day: day_index, trip: trip_index, priced:, amount: (format("%.2f", result.amount) if priced),
        amount_with_gst: (Bookings::Estimate.with_gst(result.amount, @gst) if priced), distance_note: (result.distance_note if priced) }
    end

    def summary(rows)
      priced = rows.select { it[:priced] }
      total = priced.sum { it[:amount].to_d }
      every = rows.any? && priced.size == rows.size
      note = if priced.any? then "#{'Not every trip has a price yet. ' unless every}This is an estimate. #{company} confirms the final price before the trip."
      else "#{company} confirms the price when they reply."
      end
      { trips: rows, total: (format("%.2f", total) if priced.any?), gst_on: @gst.added?,
        total_with_gst: (Bookings::Estimate.with_gst(total, @gst) if priced.any?), all_priced: every, note: }
    end

    def company = @form.company.decorate.display_name

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue Date::Error
      Date.current
    end
  end
end
