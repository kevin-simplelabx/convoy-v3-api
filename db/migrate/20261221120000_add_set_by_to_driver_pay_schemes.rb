# V6-C1 Pay Scheme Assignments show who set each row and when (Pay Rate Overrides already had it).
class AddSetByToDriverPaySchemes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_column :driver_pay_schemes, :set_by_id, :bigint
    add_column :driver_pay_schemes, :set_at, :datetime
    add_index :driver_pay_schemes, :set_by_id, algorithm: :concurrently
    add_foreign_key :driver_pay_schemes, :users, column: :set_by_id, validate: false
  end
end
