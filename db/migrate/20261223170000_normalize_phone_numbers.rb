# V7-G4: the phone columns that were free text now follow the one rule (PhoneNormalizer): E.164, a number without a country
# code taking its company's region. A number that can't be read stays as typed. Data only, safe to run again; no audit
# rows (the number is the same, only its spelling changes).
class NormalizePhoneNumbers < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  COLUMNS = {
    "trips" => %w[requestor_phone guest_phone contractor_contact_phone],
    "vehicles" => %w[driver_phone],
    "external_vehicle_submissions" => %w[driver_phone company_phone],
    "attendants" => %w[phone],
    "trip_stop_students" => %w[phone phone2],
    "route_list_version_students" => %w[phone phone2],
    "bookings" => %w[coordinator_phone],
    "booking_trips" => %w[contact_phone],
    "bus_requests" => %w[parent_phone],
    "school_riders" => %w[parent_contact],
    "family_guardians" => %w[phone],
    "clients" => %w[phone],
    "client_contacts" => %w[phone],
    "operators" => %w[phone],
    "workshops" => %w[phone],
    "companies" => %w[ops_phone ops_whatsapp]
  }.freeze
  # family_guardians have no company_id of their own.
  COMPANY_JOINS = {
    "companies" => "JOIN companies c ON c.id = t.id",
    "family_guardians" => "JOIN families f ON f.id = t.family_id JOIN companies c ON c.id = f.company_id"
  }.freeze
  BATCH = 1_000

  def up
    safety_assured do # data only: short updates row by row, outside a transaction
      COLUMNS.each { |table, columns| columns.each { |column| normalize(table, column) } }
    end
  end

  def down; end

  private

  def normalize(table, column)
    join = COMPANY_JOINS.fetch(table, "JOIN companies c ON c.id = t.company_id")
    last_id = 0
    loop do
      rows = select_rows(<<~SQL.squish)
        SELECT t.id, t.#{column}, c.country FROM #{table} t #{join}
        WHERE t.id > #{last_id} AND t.#{column} IS NOT NULL AND t.#{column} !~ '^\\+[0-9]{7,15}$'
        ORDER BY t.id LIMIT #{BATCH}
      SQL
      break if rows.empty?

      rows.each do |id, value, country|
        normalized = PhoneNormalizer.free(value, region: country)
        next if normalized == value
        # client_contacts, attendants... allow NULL; a NOT NULL column never turns blank.
        next if normalized.nil? && !column_nullable?(table, column)

        execute("UPDATE #{table} SET #{column} = #{quote(normalized)} WHERE id = #{id.to_i}")
      end
      last_id = rows.last.first
    end
  end

  def column_nullable?(table, column) = columns(table).find { it.name == column }.null
end
