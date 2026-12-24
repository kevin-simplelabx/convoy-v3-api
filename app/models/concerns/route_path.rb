# A route point's road pins to the next point in travel order (V7-R6): `path_after` = [[lat, lng], ...], empty = the
# road the router picks. Trip stops and booking points use it. The API reads and writes it as `vias: [{ lat, lng }]`.
module RoutePath
  extend ActiveSupport::Concern

  MAX_PINS = 25

  included do
    validate :path_after_valid
  end

  # The API shape: [{ lat, lng }].
  def vias = path_after.map { |lat, lng| { lat: lat&.to_f, lng: lng&.to_f } }

  # Takes [{ lat, lng }] or [[lat, lng]] (a multipart list may come as a hash keyed "0", "1"...); blank = Reset Path.
  def vias=(list)
    list = list.to_h if list.respond_to?(:permitted?)
    list = list.values if list.is_a?(Hash)
    self.path_after = Array(list).map do |v|
      v = v.to_h.with_indifferent_access if v.respond_to?(:to_h) && !v.is_a?(Array)
      lat, lng = v.is_a?(Array) ? v : [ v[:lat], v[:lng] ]
      [ RoutePath.number(lat), RoutePath.number(lng) ]
    end
  end

  # Clears the path of every point whose leg changed (its own pin, or the next point: moved, added, removed or put in
  # another order) unless the same edit also sent a new path for it. The last point has nothing after it.
  # now: the points in travel order after the edit; before: { point => [leg, path] } for the points that existed before
  # (RoutePath.legs of the old order, keyed by the same objects).
  def self.clear_stale(now, before)
    now.each_with_index do |point, i|
      after = now[i + 1]
      next point.path_after = [] if after.nil?

      leg, path = before[point]
      next if leg.nil? || leg == [ pin(point.lat, point.lng), pin(after.lat, after.lng) ]

      point.path_after = [] if point.path_after == path
    end
  end

  # { point => [[own pin, next pin], path] } for a list in travel order, read with `read` (:itself or :in_database).
  def self.legs(list, read: :itself)
    value = ->(p, attr) { read == :in_database ? p.attribute_in_database(attr) : p.public_send(attr) }
    list.each_with_index.to_h do |p, i|
      after = list[i + 1]
      [ p, [ [ pin(value.(p, :lat), value.(p, :lng)), after && pin(value.(after, :lat), value.(after, :lng)) ], value.(p, :path_after) ] ]
    end.compare_by_identity
  end

  def self.pin(lat, lng) = lat && lng ? [ lat.to_d.round(6), lng.to_d.round(6) ] : nil
  def self.number(value) = value.is_a?(Numeric) ? value : Float(value.to_s, exception: false)

  private

  def path_after_valid
    return errors.add(:vias, "A road between two points takes up to #{MAX_PINS} pins. Remove some and save again") if path_after.size > MAX_PINS

    ok = path_after.all? { |lat, lng| lat && lng && (-90..90).cover?(lat) && (-180..180).cover?(lng) }
    errors.add(:vias, "A road pin has no place on the map. Move it on the map, or remove it") unless ok
  end
end
