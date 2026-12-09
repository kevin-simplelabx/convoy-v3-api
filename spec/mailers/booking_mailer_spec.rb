require "rails_helper"

# E14 billing lines: the fee invoice number is said only when there is one (none for Convoy App personal bookings, which
# are refunded in the app, or under Manual invoicing until finance marks the invoice done).
RSpec.describe BookingMailer do
  let(:company) { create(:company, name: "SimpleDrive") }
  let(:booking) do
    within_tenant(company) { Booking.create!(client: create(:client, name: "Google"), number: "SD27000142", coordinator_name: "Rachel Tan", source: "portal") }
  end

  def row(billing:, invoice: nil, **money)
    within_tenant(company) do
      r = booking.cancellations.create!(company_id: company.id, kind: "cancellation", status: "done", scope: "booking", source: "portal",
                                        requested_by_name: "Mei Lin Ong", requested_at: Time.current, cancelled_at: Time.current,
                                        policy_fee: 90, fee: 90, billing:, bill_to_name: "rachel.tan@gmail.com", **money)
      allow(r).to receive(:documents).and_return(invoice ? [ ClientInvoice.new(kind: "invoice", number: invoice) ] : [])
      r
    end
  end

  def text(r) = within_tenant(company) { described_class.cancellation_update(r, "rachel.tan@gmail.com", "Rachel Tan").text_part.body.to_s.squish }

  it "names the fee invoice when it has a number" do
    expect(text(row(billing: "refund", invoice: "SD27000088", paid_amount: 360, refund_amount: 270)))
      .to include("SimpleDrive will refund S$270.00 (S$360.00 paid, less the cancellation fee). Invoice SD27000088 for the fee is sent to rachel.tan@gmail.com.")
  end

  it "leaves the invoice sentence out when there is no number yet" do
    refund = text(row(billing: "refund", paid_amount: 360, refund_amount: 270))
    expect(refund).to include("SimpleDrive will refund S$270.00 (S$360.00 paid, less the cancellation fee).")
    expect(refund).not_to include("Invoice")

    due = text(row(billing: "due", paid_amount: 50, due_amount: 40))
    expect(due).to include("S$40.00 of the cancellation fee is still to pay after what you paid for these trips.")
    expect(due).not_to include("Invoice")
  end
end
