# Bus Attendants (own and managed, V8-D1): read by everyone in the company, changed with the vehicles permission
# (FleetPolicy). NRIC files (Q14) only while the company switch is on, and only for users who change the fleet (never
# Convoy Admin, which writes nothing in a company): with it off they are hidden (counts only, no links, no uploads).
class AttendantPolicy < FleetPolicy
  PLACE = [ :id, :name, :address, :lat, :lng, :street_view_url, :note, :attendant_note, :notes_split, :_destroy,
            *PlaceFields::PARAMS, { photos_attributes: TripPolicy::PHOTOS } ].freeze

  def show? = true
  def files? = update?
  def link? = show?

  # The NRIC files can be listed, added, removed and linked.
  def nric? = update? && record_company_nric?

  def permitted_attributes
    [ :kind, :name, :phone, :email, :notes, :photo, :remove_photo, :licence_valid_until,
      :employer_operator_id, :employer_name, :employer_phone,
      { usual_pickup_attributes: PLACE, usual_dropoff_attributes: PLACE } ]
  end

  private

  def record_company_nric?
    company = record.is_a?(Attendant) ? record.company : ActsAsTenant.current_tenant
    company&.attendant_nric_files_enabled?
  end
end
