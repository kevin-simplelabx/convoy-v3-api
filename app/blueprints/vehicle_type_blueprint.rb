class VehicleTypeBlueprint < ApplicationBlueprint
  # seats = the most seats; min_seats = the fewest when a range (nil = exactly seats); body_seats = seats of the body
  # when bigger (nil = seats); seats_text "9–11 seats", label "Minibus | 9–11 seats", short "Minibus 9–11 seats".
  fields :key, :name, :seats, :min_seats, :vip, :body_seats, :seats_text, :label, :short, :tyre_layout, :tyre_text, :position, :custom
  field(:enabled) { |t, options| options[:disabled_ids] ? options[:disabled_ids].exclude?(t.id) : true }
  # Vehicle Types page: own buses and operator buses of this type (picked, else suggested from their seats).
  field(:own_count) { |t, options| options[:fleet]&.dig([ t.id, true ]).to_i }
  field(:operator_count) { |t, options| options[:fleet]&.dig([ t.id, false ]).to_i }
end
