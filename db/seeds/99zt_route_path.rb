# V7-R6: road pins on a stop (trip_stops.path_after, `vias` in the API). The recurring charter on Eric Pang's PD997M
# (99zs) goes from Marina Bay Sands to HarbourFront along Keppel Road instead of the router's road, so the trip form and
# the Driver app route show the pins. Safe to run twice (set only while the stop has none).
with_company("SD") do
  trip = Trip.kept.find_by(label: "seed-recurring-charter")
  stop = trip&.stops&.find_by(position: 0, direction: 1)
  if stop && stop.path_after.empty?
    stop.update!(vias: [ { lat: 1.2766, lng: 103.8466 }, { lat: 1.2713, lng: 103.8352 } ])
  end
end
