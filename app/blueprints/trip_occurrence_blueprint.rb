# One run on the Scheduler.
class TripOccurrenceBlueprint < ApplicationBlueprint
  fields :key, :date, :trip_id, :trip_run_id, :run_key, :slot_no, :part, :trip_label, :kind, :title, :route_text, :client_id,
         :pax, :status, :vehicle_id, :original_vehicle_id, :operator_id, :price, :trip_value, :operator_cost, :shift_minutes,
         :issue_reason, :issue_raised_at, :cancelled_at, :missed_at, :started_at, :ended_at, :starts_at, :ends_at, :ends_next_day, :overridden_fields, :lock_version,
         :replacement_id, :trip_assignment_id
  field(:route_stops) { |o| o.route_stops }
  # This Date Only: why the time changed (card icon + tooltip); null at the usual time.
  field(:time_change) { |o| o.time_change_info }
  # Driver Time Off over this run on its bus, not marked Keep (Scheduler only; tooltip "Driver {name}: {label} at this time").
  field(:time_off, if: ->(_name, _o, options) { options.key?(:time_offs) }) do |o, options|
    t = options[:time_offs][[ o.id, o.date ]]
    t && { id: t.id, driver_name: t.person&.name, kind: t.kind, label: t.label, from: t.span_hm.first, to: t.span_hm.last }
  end
  field(:client_name) { |o| o.client&.name }
  field(:start_time) { |o| o.start_time_hm }
  field(:end_time) { |o| o.end_time_hm }
  # The usual start (V8-R6): before the calendar's Changed Times / Early / Late and This Date Only.
  field(:usual_start_time) { |o| o.usual_start_time_hm }
  field(:grid_status) { |o| o.grid_status }
  # The bus came after the start (also once completed); grid_status is "after" until then.
  field(:assigned_after_start) { |o| o.assigned_after_start? }
  field(:driver) { |o| o.driver_info(preferred_name: true) }
  field(:plate) { |o| o.vehicle&.plate }
  # The bus a replacement moved this run from: the grid draws a ghost on it.
  field(:original_plate) { |o| o.original_vehicle&.plate }
  field(:recurring) { |o| o.recurring }
  field(:color) { |o| o.color }
  # Dry Run card (grey, hatched): { goal, due_at, photo_stops, source, ... }; null on other runs.
  field(:dry_run) { |o| o.trip&.decorate&.dry_run_info }
  field(:school_route_id) { |o| o.school_route_id }
  # Two-way trips: the other trip of the pair (purple link line from the outbound run to its return).
  field(:pair_trip_id) { |o| o.trip&.pair_id }
  field(:is_return) { |o| o.trip&.is_return || false }
  field(:school_name) { |o| o.school&.short }
  field(:group_key) do |o|
    gid = o.trip_run&.slots&.find { |s| s.slot_no == o.slot_no }&.trip_run_group_id
    gid && "g#{gid}"
  end

  # A row of the Trips page.
  view :list do
    field(:status_group) { |o| o.status_group }
    field(:customer) { |o| o.customer }
    field(:vehicle_seats) { |o| o.vehicle&.seats }
    field(:required_vehicle_type) { |o| o.required_vehicle_type }
    field(:operator) { |o| o.operator && { id: o.operator.id, name: o.operator.name, kind: o.operator.kind } }
  end

  view :drawer do
    # Why the Time Changed block: the time change with its files.
    field(:time_change) { |o| o.time_change_info(files: true) }
    field(:replacement) { |o| o.replacement && ReplacementBlueprint.render_as_hash(o.replacement.decorate) }
    # The banner notice active on this run now (shown at the top of the drawer).
    field(:notice) do |o|
      n = if o.school_route_id
            Notice.active_at(Time.current).for_school.banners.where(school_id: o.school&.id).includes(:route_targets, :created_by)
                  .order(:starts_at).find { |x| x.covers_route?(o.school_route_id) }
      else
            Notice.active_at(Time.current).banners.where(trip_id: o.trip_id).includes(:created_by, runs: :trip_run).order(:starts_at).find { |x| x.covers_run?(o.trip_run_id) }
      end
      n && { id: n.id, message: n.message, ends_at: n.ends_at, by: n.created_by&.name }
    end
    # School Run Parent Tracking Link of this trip × slot while it is on (V6-D1); null when none or not a recurring School Run.
    field(:parent_link) do |o|
      link = o.trip&.school_run? && o.trip.recurring? && o.school_route_id.nil? && TrackingLink.series_for(o)
      link ? { token: link.token, valid_until: link.valid_until } : nil
    end
    field(:trip) { |o| o.trip && TripBlueprint.render_as_hash(o.trip.decorate, view: :full) }
    field(:route) { |o| o.route_detail }
    # Standby Area row for this run: null = the trip has none; needed false = "Not needed for this run" (shuttle).
    field(:standby) { |o| o.standby_row }
    field(:cancelled_by) { |o| o.cancelled_by&.name }
    # V8-A3: the run's booking trip is cancelled (the client cancelled it): Restore brings the run back but the booking
    # stays cancelled and no email goes out, so the FE asks first.
    field(:booking_trip_cancelled) { |o| o.trip&.booking_trip&.cancelled? || false }
    field(:issue_raised_by) { |o| o.issue_raised_by&.name }
    # Force End Trip: who ended it (null when the driver ended it in the app).
    field(:ended_by) { |o| o.ended_by&.name }
    # driver | force_end | office | auto; null while the run is not completed.
    fields :completed_via
    # The Completed switch (V7-A3): { by, at } while on; can_office_done = show it enabled to this user.
    field(:office_done) { |o| o.office_done? ? { by: o.ended_by&.name, at: o.ended_at } : nil }
    field(:can_office_done) { |o, options| o.office_switchable? && TripOccurrencePolicy.new(options[:user], o).office_done? }
    # Shuttle runs: how often this run was on another bus lately (suggest a regular bus or No Fixed Bus).
    field(:bus_pattern) { |o| Occurrences::BusPattern.call(o) }
    field(:changes) do |o|
      o.audits.includes(:user).order(:created_at).map { |a| { at: a.created_at, by: a.user&.name, action: a.action, changes: a.audited_changes } }
    end
  end
end
