# How much of an offer is the CCA bus charged per billing period (user 2026-12-29): 0 = it was not part of what was agreed, so its fee
# is billed on top once the child takes it. Offers made before this stay null = not known: never added, the office is told on the draft.
class AddCcaAmountToBusRequestFareOffers < ActiveRecord::Migration[8.1]
  def change
    add_column :bus_request_fare_offers, :cca_amount, :decimal, precision: 12, scale: 2
  end
end
