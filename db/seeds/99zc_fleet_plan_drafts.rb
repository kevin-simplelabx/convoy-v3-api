# V4-F3: Plan drafts for SimpleDrive, from the first Monday at least two weeks ahead.
#   "January changes" (open, by ops@): two fixed trips moved to the bus Best Bus ranks first, and one bus's default driver changed.
#   "Term 1 school bus" (applied by dispatch@, who has `vehicles` only, so nothing was written): one move waits for approval as a
#     pending request (a School Bus route when one runs that day, else a trip).
# Found by name, so a second run changes nothing.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  dispatch = User.find_by!(email: "dispatch@simpledrive.sg")
  date = (Date.current + 14).then { it.monday? ? it : it.next_occurring(:monday) }
  items = FleetPlan::Live.call(date:, money: false)
  best_bus = lambda do |item|
    FleetPlan::BestBus.call(date:, key: item.key)[:buses].find { it[:vehicle_id] != item.vehicle_id && it[:ownership] == "own" && %w[good unk tight].include?(it[:verdict]) }
  end

  unless FleetPlanDraft.exists?(name: "January changes")
    draft = FleetPlan::Drafts::Create.call(user: ops, name: "January changes", effective_from: date, note: "New contracts from the first week of term")
    moved = 0
    items.select { it.trip && it.vehicle_id }.sort_by { [ it.trip.id, it.start ] }.each do |item|
      break if moved == 2

      to = best_bus.(item) or next
      FleetPlan::Drafts::Move.call(draft: draft.reload, key: item.key, vehicle_id: to[:vehicle_id])
      moved += 1
    end
    buses = Vehicle.kept.own.order(:plate).to_a
    current = FleetPlan::Home.default_drivers(buses, date)
    bus = buses.find { current[it.id] }
    spare = Driver.where(status: "active").where.not(id: current.values.map(&:id)).order(:id).first
    FleetPlan::Drafts::SetDriver.call(draft: draft.reload, vehicle_id: bus.id, driver_id: spare.id) if bus && spare
  end

  unless FleetPlanDraft.exists?(name: "Term 1 school bus")
    item = items.find { it.route && it.vehicle_id && best_bus.(it) } || items.find { it.trip && it.vehicle_id && best_bus.(it) }
    if item
      draft = FleetPlan::Drafts::Create.call(user: dispatch, name: "Term 1 school bus", effective_from: date)
      FleetPlan::Drafts::Move.call(draft: draft.reload, key: item.key, vehicle_id: best_bus.(item)[:vehicle_id])
      FleetPlan::Apply.call(draft: draft.reload, user: dispatch, force: true)
    end
  end
end
