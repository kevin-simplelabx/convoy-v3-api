# V8-B6: When They Pay is always one of the three choices (no "Default"): existing empty values get their kind's choice
# (company / transport company monthly, individual before the trip), then NOT NULL. clients.pay_day = the usual day of the
# following month a monthly client pays (1-30, 31 = last day); reference only, kept only with payment_timing = month.
class AddPayDayAndRequirePaymentTimingOnClients < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def up
    add_column :clients, :pay_day, :integer, limit: 2
    add_check_constraint :clients, "pay_day IS NULL OR (pay_day BETWEEN 1 AND 31 AND payment_timing = 'month')", name: "clients_pay_day", validate: false
    validate_check_constraint :clients, name: "clients_pay_day"

    safety_assured { execute "UPDATE clients SET payment_timing = CASE WHEN kind = 'individual' THEN 'before' ELSE 'month' END WHERE payment_timing IS NULL" }
    add_check_constraint :clients, "payment_timing IS NOT NULL", name: "clients_payment_timing_not_null", validate: false
    validate_check_constraint :clients, name: "clients_payment_timing_not_null"
    change_column_null :clients, :payment_timing, false
    remove_check_constraint :clients, name: "clients_payment_timing_not_null"
  end

  def down
    change_column_null :clients, :payment_timing, true
    remove_check_constraint :clients, name: "clients_pay_day"
    remove_column :clients, :pay_day
  end
end
