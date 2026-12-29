# Trips: every company user may create, edit and delete them (the Scheduler has no separate permission).
class TripPolicy < ApplicationPolicy
  FIELDS = %i[kind client_id client_site_id title label starts_on start_time end_time hours end_mode ends_on occurrence_count
              skip_public_holidays calendar_id pax luggage_on luggage_cabin luggage_medium luggage_large luggage_extra_large
              luggage_oversized vehicles_count requestor_name requestor_email requestor_phone guest_is_requestor guest_name
              guest_phone notes business_unit project booking_ref airport_direction flight_number flight_time flight_city terminal
              wait_minutes meet_and_greet signboard_name meet_and_greet_fee price price_per price_set price_basis hourly_rate
              trip_value trip_value_mode trip_value_rounding operator_cost operator_cost_basis operator_cost_way
              operator_cancel_rule subcontracted
              client_end_customer_id bill_to commission_kind commission_value service_for contractor_contact_name contractor_contact_phone require_contractor_app partner_app_id contractor_app_name contractor_app_android contractor_app_ios
              shuttle_return shuttle_separate_return price_by trip_value_per trip_value_return approved_riders_only
              seat_reservation head_count route_tags route_label route_color no_fixed_bus direction paid_months_mode unpaid_month_share
              charge_no_school_days payer_split_by stop_times_set end_source route_list_name before_order lock_version].freeze
  # route_list_name (V8-E1): from the route list review's trip_attributes (file name or "Pasted list 25/12/2026").
  PHOTOS = [ :id, :photo, :position, :_destroy ].freeze
  # V7-R6: a stop's road pins to the next stop ([] = Reset Path).
  VIA = %i[lat lng].freeze
  # school_client_id (V7-G2): which of the trip's schools the stop / student is for.
  STUDENT = %i[id position name class_name parent_name phone phone2 phone2_name note school_client_id _destroy].freeze
  # V8-C1: place {name, lat, lng, address} (the place picked), address_by_hand, notes_split (PlaceFields).
  STOP = [ :id, :direction, :position, :name, :return_name, :use, :address, :lat, :lng, :driver_note, :rider_note, :notes_split, :street_view_url,
           :client_site_id, :scheduled_time, :school_client_id, :_destroy, *PlaceFields::PARAMS,
           { photos_attributes: PHOTOS, students_attributes: STUDENT, vias: VIA } ].freeze
  RUN_SLOT = %i[id slot_no vehicle_id unassigned group_key _destroy].freeze
  # times: one per stop in travel order of the run's direction ("07:30", "" where it skips the stop)
  RUN = [ :id, :direction, :position, :trip_value, :standby_needed, :_destroy, { times: [], slots_attributes: RUN_SLOT } ].freeze
  # Dry Run (V4-D1): New Trip > Dry Run and its edits; Driver app times are never sent from Convoy OS.
  DRY_RUN = %i[goal photo_mode due_at note].freeze
  # POST /trips/:id/dry_run (Create Dry Run in the Scheduler drawer).
  CREATE_DRY_RUN = %i[date start_time vehicle_id goal photo_mode due_at note].freeze
  PRICE_CELL = %i[row col amount].freeze
  REQUIREMENT = %i[id vehicle_type_id count _destroy].freeze
  SLOT = %i[id slot_no vehicle_id price _destroy].freeze
  STANDBY = [ :id, :same, :location, :minutes, :lat, :lng, :address, :note, :street_view_url, :_destroy, *PlaceFields::PARAMS,
              { photos_attributes: PHOTOS } ].freeze
  # V8-D3 School Run: Pick Up / Drop Off Bus Attendant. from_usual: fill the place from the attendant's usual point.
  ATTENDANT = [ :id, :attendant_id, :at, :time, :from_usual, :name, :address, :lat, :lng, :street_view_url, :note, :attendant_note,
                :notes_split, :_destroy, *PlaceFields::PARAMS, { photos_attributes: PHOTOS } ].freeze
  # V7-G2 School Run: the schools in order and Who Do You Bill? (share_value with 2+ payers).
  SCHOOL = %i[client_id calendar_id charge_no_school_days].freeze
  PAYER = %i[client_id share_value].freeze
  # permit syntax (not expect): nested lists may come as JSON arrays or as multipart hashes keyed "0", "1"...
  NESTED = { stops_attributes: STOP, vehicle_requirements_attributes: REQUIREMENT,
             vehicle_slots_attributes: SLOT, standby_attributes: STANDBY, attachments_attributes: %i[id file _destroy],
             attendant_pickup_attributes: ATTENDANT, attendant_dropoff_attributes: ATTENDANT,
             runs_attributes: RUN, dry_run_attributes: DRY_RUN, price_table: PRICE_CELL, route_tags: [], unpaid_months: [],
             schools: SCHOOL, payers: PAYER }.freeze # route_tags: a list, or text with commas
  RETURN = [ :start_time, :end_time, :stop_times_set, :end_source, :return_billing, { stops_attributes: STOP, vehicle_slots_attributes: SLOT, standby_attributes: STANDBY } ].freeze

  # V9-R3 When to Tell Them (RouteChanges::TellTimes).
  TELL = %i[driver_mode driver_at others_mode others_at].freeze

  def permitted_attributes = [ *FIELDS, { days: [] }, NESTED ]

  def dry_run? = create?
end
