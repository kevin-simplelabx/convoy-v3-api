class CompanyBlueprint < ApplicationBlueprint
  fields :name, :short_name, :display_name, :code, :country, :timezone, :theme_color,
         :date_format, :time_format, :observed_holidays, :business_units_enabled, :status
  # HR > Earnings > Show Pay to Drivers in the Driver App: live | confirmed | off.
  field :pay_visibility

  # Paid add-ons Convoy Admin switched on for this company (read-only here): the trip form hides School Run / Corporate Shuttle (and the Staff Access card) / Import Route List when off.
  field(:addons) { |company| { school_run: company.school_run_enabled, corporate_shuttle: company.corporate_shuttle_enabled, import_route_list: company.route_list_import_enabled } }

  field(:logo) { |company| company.logo_info }

  # Company Settings page. Pass actor: (the signed-in user) for can_edit.
  view :settings do
    fields :country_set_at
    # Business registration number (Company Profile; Convoy Admin sees it on Sign-ups), unique when set.
    field :uen
    # Operations contacts drivers see in the Convoy Driver app (Contact Operations).
    fields :ops_hours, :ops_email, :website, :depot_address
    field(:ops_whatsapp) { |r| PhoneNormalizer.display(r.ops_whatsapp) }
    field(:ops_phone) { |r| PhoneNormalizer.display(r.ops_phone) }
    # Pin of the depot address (Plan's company depot); empty = no pin, so Plan counts no distance to it.
    fields :depot_lat, :depot_lng
    # Minutes after a pick-up point's planned time the Driver app waits for the children expected there.
    field :pickup_grace_minutes
    # V8-D1 (Q14): NRIC files of bus attendants can be added and opened (Convoy Admin sets it; read only for the company).
    field(:attendant_nric_files_enabled) { |company| company.attendant_nric_files_enabled? }
    # Scheduler window (Operating Hours card): minutes after midnight + "HH:MM". To < From = runs past midnight.
    fields :operating_from, :operating_to
    field(:operating_from_hm) { |company| company.operating_from_hm }
    field(:operating_to_hm) { |company| company.operating_to_hm }

    field(:country_locked) { |company| company.country_locked? }
    field(:country_set_by) { |company| company.country_set_by && { id: company.country_set_by.id, name: company.country_set_by.shown_name } }
    field(:country_request) do |company|
      r = company.pending_country_request
      r && CompanyCountryRequestBlueprint.render_as_hash(r)
    end
    field(:can_edit) { |company, options| options[:actor] ? Pundit.policy!(options[:actor], company).update? : false }
  end

  # Convoy Admin > Transport Companies. Pass stats: { company_id => { admin:, schools:, users: } } and current_id (the
  # company opened for this sign-in).
  view :platform do
    include_view :settings
    field(:verified) { |c| c.verified? }
    fields :verified_at, :school_run_enabled, :corporate_shuttle_enabled, :route_list_import_enabled, :external_vehicle_cap, :accepts_personal_bookings, :created_at

    # The contact (Sign-ups): the company's Super Admin { name, email, mobile }.
    field(:admin) { |c, o| o.dig(:stats, c.id, :admin) }
    # Sign-ups: new | using (first run ended, activated_at) | suspended; own vehicles kept; Driver accounts connected (pending + active).
    field(:usage) { |c| c.usage }
    field :activated_at
    field(:fleet_size) { |c, o| o.dig(:stats, c.id, :fleet_size).to_i }
    field(:drivers_connected) { |c, o| o.dig(:stats, c.id, :drivers_connected).to_i }
    field(:schools_count) { |c, o| o.dig(:stats, c.id, :schools).to_i }
    field(:users_count) { |c, o| o.dig(:stats, c.id, :users).to_i }
    field(:is_current) { |c, o| c.id == o[:current_id] }
  end
end
