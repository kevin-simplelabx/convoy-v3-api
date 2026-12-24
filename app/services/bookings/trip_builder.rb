# Puts the booking form's values for one trip onto a BookingTrip in memory: fields, points of each way, standby
# areas and vehicles. The trip's old children must be gone (Save deletes them first).
module Bookings
  class TripBuilder
    FIELDS = %i[kind label start_time return_time hours airport_direction flight_number terminal wait_minutes meet_and_greet
                signboard_name pax adults luggage_on luggage_cabin luggage_medium luggage_large luggage_extra_large luggage_oversized
                contact_name contact_phone note distance_km return_distance_km].freeze
    POINT_FIELDS = %i[name address lat lng use note address_by_hand place].freeze
    # V7-F1: road pins to the next point of the same way, [{ lat, lng }]; empty = the road the router picks (Reset Path).
    # V8-C1: place {name, lat, lng, address} (the place picked, Reset Pin) and address_by_hand (PlaceFields).
    POINT_PERMIT = [ *POINT_FIELDS - %i[place], { vias: %i[lat lng] }, *PlaceFields::PARAMS - %i[address_by_hand] ].freeze
    STANDBY_FIELDS = [ :same, :location, :minutes, :lat, :lng, :address, :note, *PlaceFields::PARAMS ].freeze
    STANDBY_KEYS = %i[same location minutes lat lng address note address_by_hand place].freeze
    PERMIT = [ *FIELDS, { points: POINT_PERMIT }, { back_points: POINT_PERMIT }, { standby: STANDBY_FIELDS },
               { return_standby: STANDBY_FIELDS }, { vehicles: %i[vehicle_type_id count] } ].freeze

    # old_points: the trip's points before this edit (copies, Save deletes the rows first). A leg whose points changed
    # loses its pins unless the same edit sends new ones.
    def self.call(trip, params, old_points: []) = new(trip, params.to_h.deep_symbolize_keys, old_points).call

    def initialize(trip, params, old_points = [])
      @trip = trip
      @params = params
      @old_points = old_points
    end

    def call
      @trip.assign_attributes(@params.slice(*FIELDS))
      @trip.airport_direction = @trip.airport? ? (@trip.airport_direction || "arrival") : nil
      @trip.return_time = nil unless @trip.two_way?
      @trip.hours = nil unless @trip.disposal?
      points("out", @params[:points])
      points("back", @params[:back_points]) if @trip.two_way?
      clear_stale_paths
      standby("out", @params[:standby])
      standby("back", @params[:return_standby]) if @trip.two_way?
      Array(@params[:vehicles]).each do |v|
        @trip.vehicles.build(vehicle_type_id: v[:vehicle_type_id], count: v[:count].to_i) if v[:count].to_i.positive?
      end
      @trip
    end

    private

    def points(leg, list)
      old = @old_points.select { it.leg == leg }.index_by(&:position)
      Array(list).each_with_index do |p, i|
        name = p[:name].to_s.strip
        point = @trip.points.build(p.slice(*POINT_FIELDS, :vias).merge(leg:, position: i, name:, use: p[:use].presence || "both"))
        keep_spot(point, old[i], p)
      end
    end

    # V8-C1: never look a point up again by its name once it has a position. A form that sends only names (Client Portal,
    # Convoy App, the public form) keeps the spot the office set when the point at that place keeps its name.
    def keep_spot(point, before, sent)
      return if before.nil? || before.pin.nil? || sent.key?(:lat) || sent.key?(:lng) || before.name.casecmp(point.name) != 0

      spot = before.place_where
      spot.delete("address") if sent.key?(:address)
      point.assign_attributes(spot)
    end

    # Points are rebuilt each save: match the old and new ones by way and position (V7-R6 RoutePath rules).
    def clear_stale_paths
      %w[out back].each do |leg|
        old = @old_points.select { it.leg == leg }.sort_by(&:position)
        now = @trip.points.select { it.leg == leg }.sort_by(&:position)
        next if now.empty?

        legs = RoutePath.legs(old)
        RoutePath.clear_stale(now, now.zip(old).to_h { |n, o| [ n, o && legs[o] ] }.compare_by_identity)
      end
    end

    def standby(leg, value)
      return if value.blank?

      @trip.standbys.build(value.slice(*STANDBY_KEYS).merge(leg:, same: ActiveModel::Type::Boolean.new.cast(value[:same]) || false,
                                                              location: value[:location].to_s.strip, minutes: value[:minutes].presence || 10))
    end
  end
end
