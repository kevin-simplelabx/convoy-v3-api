# A route change on its trip (V9-R3 / C2): what changes, from when, who has been told. Times in the lines are in the company's
# Time Format. Shown until a week after it starts (show_until).
class RouteChangeBlueprint < ApplicationBlueprint
  fields :source, :one_day, :created_at
  field(:from) { |c| c.from_on }
  field(:show_until) { |c| c.from_on + 7 }
  field(:by) { |c| c.created_by && { id: c.created_by.id, name: c.created_by.shown_name } }
  field(:changes) { |c| RouteChangeText.lines(c.items) }
  # state: waiting (at = when) | told (at) | no_driver
  field(:driver) do |c|
    state = if c.driver_sent_at then "told" elsif c.tell_driver_at then "waiting" else "no_driver" end
    { state:, at: c.driver_sent_at || c.tell_driver_at, count: c.drivers_told, names: c.trips.filter_map { (it.driver || it.operator_driver)&.name } }
  end
  # null when it concerns nobody else. state: waiting | told | not_told (Do Not Tell) | recorded (School Run parents: no Convoy App
  # link, so nobody is messaged)
  field(:others) do |c|
    next unless c.others

    recorded = c.others == "parents" && c.trip_id
    state = if c.others_mode == "none" then "not_told" elsif c.others_waiting? then "waiting" else recorded ? "recorded" : "told" end
    { who: c.others, state:, at: c.others_sent_at || c.tell_others_at, families: (c.families if c.others == "parents"), count: c.others_told }
  end
end
