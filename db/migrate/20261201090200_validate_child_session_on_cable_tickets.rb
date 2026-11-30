# Validates the foreign key and check added by AddChildSessionToCableTickets.
class ValidateChildSessionOnCableTickets < ActiveRecord::Migration[8.1]
  def change
    validate_foreign_key :cable_tickets, :child_sessions
    validate_check_constraint :cable_tickets, name: "cable_tickets_one_owner"
  end
end
