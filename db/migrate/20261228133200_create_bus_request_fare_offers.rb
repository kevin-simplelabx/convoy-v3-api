# V9-R8: the fares of a bus request as a log. source office = what the company offered (the latest one is the request's
# offer); app = the fare the parent accepted when sending the request (V9-E2). Replaces bus_requests.quote_*, offer_by, agree.
class CreateBusRequestFareOffers < ActiveRecord::Migration[8.1]
  def change
    create_table :bus_request_fare_offers do |t|
      t.references :company, null: false, foreign_key: true
      t.references :bus_request, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :source, null: false, default: "office"
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.decimal :base, precision: 12, scale: 2
      t.string :unit
      t.string :different_stops
      t.text :reason
      t.text :note
      t.date :from_on
      t.references :offered_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamptz :offered_at, null: false
      t.timestamptz :answer_by
      t.decimal :accepted_amount, precision: 12, scale: 2
      t.timestamptz :accepted_at
      t.references :accepted_by_app_account, foreign_key: { to_table: :app_accounts, on_delete: :nullify }
      t.timestamptz :declined_at
      t.timestamps
      t.index %i[bus_request_id id]
      t.check_constraint "source IN ('office', 'app')", name: "bus_request_fare_offers_source"
      t.check_constraint "different_stops IN ('higher', 'half_each', 'two_one_way')", name: "bus_request_fare_offers_different_stops"
      t.check_constraint "(accepted_at IS NULL) = (accepted_amount IS NULL) AND (accepted_at IS NULL OR declined_at IS NULL)", name: "bus_request_fare_offers_one_answer"
    end
  end
end
