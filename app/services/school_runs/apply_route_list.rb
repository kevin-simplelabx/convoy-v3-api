# Apply From (Import Route List onto a saved School Run): from the date on, the stops and students are the reviewed ones
# (Trips::SaveFrom, V9-R2); the list before stays on its own dates and shows as an Earlier List. Students already on the trip keep their key,
# so their attendance history follows them. The driver hears about it as for Edit Trip (a route change, V9-R3), at the default time.
module SchoolRuns
  class ApplyRouteList < ApplicationService
    def initialize(trip:, review:, apply_from:, user:, file_name: nil)
      @trip = trip
      @review = review
      @from = apply_from
      @user = user
      @name = file_name
    end

    def call
      @trip = @trip.on_revision(@trip.revision_in_force(@from))
      Trip.transaction do
        keys = @trip.outbound_stops.flat_map(&:students).to_h { |s| [ s.name.downcase, s.key ] }
        spots = @trip.outbound_stops.select(&:pin).index_by { it.name.downcase }
        attrs = @review[:trip_attributes].slice(:direction, :notes).compact
        attrs[:stops_attributes] = @trip.stops.map { |s| { id: s.line_id, _destroy: true } } +
                                   @review[:trip_attributes][:stops_attributes].map { |s| with_spot(with_keys(s, keys), spots) }
        attrs[:route_list_name] = @name
        attrs[:route_list_imported_at] = Time.current
        Trips::SaveFrom.call(trip: @trip, attributes: attrs, from: @from, user: @user, tell: {}).trip
      end
    end

    private

    # V8-C1: a stop already on the trip under the same name keeps its spot (pin, place picked, address, Street View);
    # it is never looked up again by its name.
    def with_spot(stop, spots)
      before = spots[stop[:name].to_s.downcase] or return stop

      stop.merge(before.place_where.symbolize_keys, street_view_url: before.street_view_url)
    end

    def with_keys(stop, keys)
      stop.merge(students_attributes: stop[:students_attributes].map { |st| st.merge(key: keys[st[:name].downcase]).compact })
    end
  end
end
