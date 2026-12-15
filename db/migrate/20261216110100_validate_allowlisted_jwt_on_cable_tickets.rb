# Validates the foreign key and check added by AddAllowlistedJwtToCableTickets.
class ValidateAllowlistedJwtOnCableTickets < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :cable_tickets, :allowlisted_jwts
    validate_check_constraint :cable_tickets, name: "cable_tickets_one_owner_v2"
  end
end
