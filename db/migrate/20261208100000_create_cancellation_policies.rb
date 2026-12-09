# Cancellation policies (V3 F1, decided 07/12/2026): the company's, a Managed Client's own, and the copy each booking
# takes when it is submitted. Tiers: "under X hours" or "on the day", charging a % of the trip price or a fixed S$ fee.
class CreateCancellationPolicies < ActiveRecord::Migration[8.1]
  def change
    create_table :cancellation_policies do |t|
      t.references :company, null: false, foreign_key: true, index: false
      t.references :client, foreign_key: true, index: false
      t.references :booking, foreign_key: { on_delete: :cascade }, index: false
      t.timestamps
      t.check_constraint "num_nonnulls(client_id, booking_id) <= 1", name: "cancellation_policies_one_owner"
      t.index :company_id, unique: true, where: "client_id IS NULL AND booking_id IS NULL", name: "index_cancellation_policies_company"
      t.index :client_id, unique: true, where: "client_id IS NOT NULL"
      t.index :booking_id, unique: true, where: "booking_id IS NOT NULL"
    end

    create_table :cancellation_policy_tiers do |t|
      t.references :company, null: false, foreign_key: true
      t.references :cancellation_policy, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false, default: 0
      t.boolean :on_the_day, null: false, default: false
      t.integer :hours
      t.string :fee_kind, null: false, default: "pct"
      t.integer :pct
      t.decimal :amount, precision: 12, scale: 2
      t.timestamps
      t.check_constraint "on_the_day = (hours IS NULL) AND (hours IS NULL OR hours > 0)", name: "cancellation_policy_tiers_when"
      t.check_constraint "(fee_kind = 'pct' AND pct BETWEEN 0 AND 100 AND amount IS NULL) OR " \
                         "(fee_kind = 'amount' AND amount >= 0 AND pct IS NULL)", name: "cancellation_policy_tiers_fee"
      t.index %i[cancellation_policy_id hours], unique: true, where: "hours IS NOT NULL", name: "index_cancellation_policy_tiers_hours"
      t.index :cancellation_policy_id, unique: true, where: "on_the_day", name: "index_cancellation_policy_tiers_one_day"
      t.index %i[cancellation_policy_id position], name: "index_cancellation_policy_tiers_on_policy"
    end
  end
end
