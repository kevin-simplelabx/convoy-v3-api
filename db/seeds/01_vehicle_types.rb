# Platform vehicle types (no company), from config/presets/vehicle_types.yml; built-in types taken off the list are
# retired (V6-A3: Double Decker removed, or kept as a custom type where something real uses it).
result = VehicleTypes::SyncPreset.call
puts "  Retired vehicle types: removed #{result[:removed].join(', ').presence || 'none'}, kept as custom #{result[:kept].join(', ').presence || 'none'}" if (result[:removed] + result[:kept]).any?
