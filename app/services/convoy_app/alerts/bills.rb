# Family bills just issued (SchoolBills::Issue): the Billing Contact of the Family is told (bills are theirs only). Bills
# the school pays, and bills of families not linked to a Family in the app, are left out. Tap opens the invoice.
module ConvoyApp
  module Alerts
    class Bills < ApplicationService
      def initialize(bills)
        @bills = Array(bills).select { it.payer == "family" && it.family_id }
      end

      def call
        return 0 if @bills.empty?

        households = Family.where(id: @bills.map(&:family_id)).pluck(:id, :household_id).to_h.compact
        billing = Alerts.adults_of(households.values.uniq, billing: true)
        Alerts.write(@bills.flat_map do |bill|
          ids = billing[households[bill.family_id]] || []
          params = { number: bill.number, period: bill.period_label, total: bill.total, due: bill.due_on }
          Alerts.rows_for(ids, kind: "bill_issued", text_key: "bill_issued", params:, company_id: bill.company_id,
                               target: "fee_invoice", target_id: bill.id, dedupe_key: "bill:#{bill.id}")
        end)
      end
    end
  end
end
