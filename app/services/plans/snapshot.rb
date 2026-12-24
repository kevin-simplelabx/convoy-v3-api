# A School Bus route plan as data, for Undo / Redo (V8-F1, Plans::Steps): the plan's own fields (name, dates, summary,
# unassigned riders, parameters, the routing run Reset goes back to, deleted or not), its routes (bus size, lock,
# hide, attendant, pay set-up, engine route, times …), their stops and riders, bus history, cover buses, prices and
# run charges. Rows keep their ids, so a route put back is the same route. Comments, the adoption (in use, adopted
# by) and Out of Date are not part of it: they are never undone.
#
# restore writes a snapshot back in one go, touching only the rows that differ: routes no longer wanted go as a hand
# delete does (Plans::DropRoute), the others are updated or put back with their ids, stops and riders are rewritten
# when they differ (no routing service call: the snapshot has the times). Audited rows carry the step's comment
# ("Undo Change bus on AM 1"); the plan always gets an audit row with it. Runs of an adopted plan re-sync.
module Plans
  module Snapshot
    module_function

    PLAN = %w[name effective_from effective_to unassigned summary params routing_run_id priority days].freeze
    SKIP = %w[company_id created_at updated_at].freeze
    # Tables hanging on the plan's routes (each points at its route by school_route_id).
    CHILDREN = {
      "stops" => SchoolRouteStop, "riders" => SchoolRouteRider, "vehicles" => SchoolRouteVehicleChange,
      "prices" => SchoolRoutePrice, "replacements" => SchoolRouteReplacement, "charges" => RouteCharge
    }.freeze
    AUDITED = %w[vehicles prices replacements charges].freeze
    RUN_PARTS = %w[routes stops riders vehicles replacements].freeze

    # charge_ids: run charges to keep in the snapshot even when they are on no route of the plan (moved elsewhere).
    def take(plan, charge_ids: [])
      route_ids = SchoolRoute.where(school_plan_id: plan.id).pluck(:id)
      charges = RouteCharge.where(school_route_id: route_ids)
      charges = charges.or(RouteCharge.where(id: charge_ids)) if charge_ids.any?
      {
        "plan" => plan.attributes.slice(*PLAN).merge("discarded" => plan.discarded?).as_json,
        "routes" => rows(SchoolRoute.where(id: route_ids)),
        "stops" => rows(SchoolRouteStop.where(school_route_id: route_ids)),
        "riders" => rows(SchoolRouteRider.where(school_route_id: route_ids)),
        "vehicles" => rows(SchoolRouteVehicleChange.where(school_route_id: route_ids)),
        "prices" => rows(SchoolRoutePrice.where(school_route_id: route_ids)),
        "replacements" => rows(SchoolRouteReplacement.where(school_route_id: route_ids)),
        "charges" => rows(charges)
      }
    end

    # Same data, same digest (keys sorted: jsonb keeps its own key order).
    def digest(snapshot) = Digest::SHA256.hexdigest(canonical(snapshot).to_json)

    def charge_ids(snapshot) = Array(snapshot["charges"]).map { it["id"] }

    # Puts the snapshot back. now = the plan's snapshot as it is (taken by the caller). Returns the parts that changed.
    def restore(plan, snap, now:, comment:)
      changed = (%w[plan routes] + CHILDREN.keys).reject { canonical(now[it]) == canonical(snap[it]) }
      return changed if changed.empty?

      keep = ids(snap["routes"])
      gone = now["routes"].reject { keep.include?(it["id"]) }.map { it["id"] }
      DropRoute.call(SchoolRoute.where(id: gone).to_a) if gone.any?
      if (changed & %w[stops riders]).any?
        SchoolRouteRider.where(school_route_id: ids(now["routes"]) - gone).delete_all
        SchoolRouteStop.where(school_route_id: ids(now["routes"]) - gone).delete_all
      end
      AUDITED.each { |k| drop_rows(CHILDREN[k], now[k], snap[k], comment) if changed.include?(k) }
      put_rows(SchoolRoute, now["routes"], snap["routes"], comment, plan.company_id) if changed.include?("routes")
      if (changed & %w[stops riders]).any?
        insert(SchoolRouteStop, snap["stops"], plan.company_id, timestamps: true)
        insert(SchoolRouteRider, snap["riders"], plan.company_id)
      end
      AUDITED.each { |k| put_rows(CHILDREN[k], now[k], snap[k], comment, plan.company_id) if changed.include?(k) }
      restore_plan(plan, snap["plan"], comment)
      resync(plan, changed, now["plan"], snap["plan"])
      changed
    end

    def rows(scope) = scope.order(:id).map { it.attributes.except(*SKIP).as_json }

    def ids(list) = Array(list).to_set { it["id"] }

    def canonical(value)
      case value
      when Hash then value.sort.to_h { |k, v| [ k.to_s, canonical(v) ] }
      when Array then value.map { canonical(it) }
      else value
      end
    end

    # Rows of an audited table that are not in the snapshot go (destroy, so the audit says so).
    def drop_rows(model, now, snap, comment)
      keep = ids(snap)
      model.where(id: Array(now).map { it["id"] }.reject { keep.include?(it) }).find_each do |row|
        row.audit_comment = comment
        row.destroy!
      end
    end

    # Rows that differ are updated, missing rows are put back with their id. A snapshot is a state the plan had, so
    # validations are not run again (a rule added since must not block an undo); the database keys still hold.
    def put_rows(model, now, snap, comment, company_id)
      current = Array(now).index_by { it["id"] }
      found = model.where(id: Array(snap).map { it["id"] }).index_by(&:id)
      Array(snap).each do |attrs|
        next if current[attrs["id"]] && canonical(current[attrs["id"]]) == canonical(attrs)

        row = found[attrs["id"]] || model.new(id: attrs["id"], company_id:)
        row.assign_attributes(attrs.except("id"))
        row.audit_comment = comment
        row.save!(validate: false)
      end
    end

    def insert(model, list, company_id, timestamps: false)
      return if list.blank?

      at = Time.current
      model.insert_all!(list.map { it.merge("company_id" => company_id).merge(timestamps ? { "created_at" => at, "updated_at" => at } : {}) })
    end

    def restore_plan(plan, attrs, comment)
      raise ApplicationService::Error, "#{plan.name} is adopted, so it cannot be deleted. Make a new plan instead" if attrs["discarded"] && plan.in_use

      plan.assign_attributes(attrs.except("discarded"))
      plan.discarded_at = attrs["discarded"] ? (plan.discarded_at || Time.current) : nil
      plan.audit_comment = comment
      plan.save!(validate: false)
    end

    # Runs of an adopted plan follow (as the hand edits do): new dates re-sync the school's runs and start the riders'
    # stops; route, stop and bus changes re-sync the plan's runs from today.
    def resync(plan, changed, before, after)
      return unless plan.in_use

      if before.values_at("effective_from", "effective_to") != after.values_at("effective_from", "effective_to")
        AcademicYears.resync(plan.school)
        AssignRiders.call(plan)
      elsif changed.intersect?(RUN_PARTS)
        Plans.resync(plan)
      end
    end
  end
end
