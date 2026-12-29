# Trips: the default view is a list row; :full is everything the trip form and drawer need.
class TripBlueprint < ApplicationBlueprint
  fields :kind, :kind_name, :title, :label, :trip_no, :trip_id, :starts_on, :ends_on, :end_mode, :days, :repeat_text,
         :vehicles_count, :pax, :price, :client_id, :route_text, :is_return, :pair_id, :lock_version
  field(:start_time) { |t| t.start_time_hm }
  field(:end_time) { |t| t.end_time_hm }
  field(:ends_next_day) { |t| t.ends_next_day }
  # V8-C2 (Ad Hoc / Charter): Set times at each stop, and where the end time came from (set | road | guess; null = not known).
  fields :stop_times_set, :end_source
  field(:client_name) { |t| t.client&.name }

  view :full do
    fields :client_site_id, :calendar_id, :hours, :occurrence_count, :skip_public_holidays, :trip_no_from, :trip_no_count,
           :luggage_on, :luggage_cabin, :luggage_medium, :luggage_large, :luggage_extra_large, :luggage_oversized,
           :requestor_name, :requestor_email, :guest_is_requestor, :guest_name, :notes,
           :business_unit, :project, :booking_ref, :airport_direction, :flight_number, :flight_city, :terminal, :wait_minutes,
           :meet_and_greet, :signboard_name, :meet_and_greet_fee, :price_per, :price_set, :price_basis, :hourly_rate,
           :trip_value, :trip_value_mode, :trip_value_rounding, :operator_cost, :operator_cost_basis, :operator_cost_way,
           :operator_cancel_rule, :subcontracted,
           :client_end_customer_id, :bill_to, :commission_kind, :commission_value, :service_for, :contractor_contact_name,
           :require_contractor_app, :partner_app_id, :contractor_app_name, :contractor_app_android, :contractor_app_ios, :return_billing, :vehicles_required_text, :created_at, :updated_at,
           :shuttle_return, :shuttle_separate_return, :price_by, :trip_value_per, :trip_value_return, :route_tags, :route_label, :route_color,
           :approved_riders_only, :seat_reservation, :head_count, :no_fixed_bus, :operator_cancel_rule, :direction,
           :paid_months_mode, :unpaid_months, :unpaid_month_share, :charge_no_school_days, :school_time_estimated, :payer_split_by,
           :route_list_name, :route_list_imported_at, :students_purged_at
    field(:contractor_contact_phone) { |r| PhoneNormalizer.display(r.contractor_contact_phone) }
    field(:guest_phone) { |r| PhoneNormalizer.display(r.guest_phone) }
    field(:requestor_phone) { |r| PhoneNormalizer.display(r.requestor_phone) }
    field(:flight_time) { |t| Clock.hm(t.flight_time) }
    field(:route_text_color) { |t| t.route_text_color }
    # V9-R2: the dates this version of the trip covers { from, until (null = as long as the trip runs), one_day, changes_on (the
    # first later change, null = none) }.
    field(:version) { |t| t.version_info }
    # V9-C2: what Edit Trip changed for the people on the bus, newest first: lines, from when, who has been told.
    field(:changes) { |t| RouteChangeBlueprint.render_as_hash(RouteChanges.of_trip(t.id)) }
    field(:partner_app) { |t| t.partner_app && PartnerAppBlueprint.render_as_hash(t.partner_app) }
    # Dry Run (V4-D1): null on other kinds.
    field(:dry_run) { |t| t.dry_run_info }
    # V7-R1: who the trip is for and who is billed (client_end_customer_id above is read from the end_customer row).
    # V7-G2: + position, share_value (2+ billed), calendar_id / charge_no_school_days (a school of a 2+ school run).
    field(:parties) do |t|
      t.parties.map do |p|
        { id: p.id, client_id: p.client_id, name: p.client.name, role: p.role, position: p.position, billed: p.billed,
          share_value: p.share_value, calendar_id: p.calendar_id, charge_no_school_days: p.charge_no_school_days }
      end
    end
    # V7-G2: a School Run's schools in order, in the shape the form sends back (`schools`), and Who Do You Bill? (`payers`).
    field(:schools) do |t|
      t.school_parties.map { |p| { client_id: p.client_id, name: p.client.name, calendar_id: p.calendar_id, charge_no_school_days: p.charge_no_school_days } }
    end
    field(:payers) { |t| t.billed_parties.sort_by(&:position).map { |p| { client_id: p.client_id, name: p.client.name, role: p.role, share_value: p.share_value } } }
    association :stops, blueprint: TripStopBlueprint
    field(:vehicle_requirements) do |t|
      t.vehicle_requirements.map { |r| { id: r.id, vehicle_type_id: r.vehicle_type_id, count: r.count, label: r.label } }
    end
    field(:vehicle_slots) do |t|
      t.vehicle_slots.map { |s| { id: s.id, slot_no: s.slot_no, vehicle_id: s.vehicle_id, plate: s.vehicle&.plate, price: s.price } }
    end
    association :standby, blueprint: TripStandbyBlueprint
    # V8-D3 School Run: the bus attendant's pick-up and drop-off, and which comes first before the stops (asked only when
    # both the pick-up and the standby are away from the first stop).
    association :attendant_pickup, blueprint: TripAttendantLegBlueprint
    association :attendant_dropoff, blueprint: TripAttendantLegBlueprint
    field :before_order
    association :runs, blueprint: TripRunBlueprint
    field(:price_table) { |t| t.price_cells.map { |c| { row: c.row_key, col: c.col_key, amount: c.amount } } }
    # Client sites the shuttle serves (two or more = Cross-site Route).
    field(:client_site_ids) { |t| t.stops.filter_map(&:client_site_id).uniq }
    field(:attachments) do |t|
      t.attachments.map { |a| { id: a.id, created_at: a.created_at }.merge(a.decorate.file_info(:file)) }
    end
    field(:pair) { |t| t.pair && { id: t.pair.id, trip_id: t.pair.trip_id_on(t.pair.starts_on), start_time: t.pair.start_time_hm, is_return: t.pair.is_return } }
  end
end
