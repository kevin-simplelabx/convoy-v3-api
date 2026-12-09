require "rails_helper"

RSpec.describe TenantMailDeliveryJob do
  include ActiveJob::TestHelper

  it "loads company records queued in a tenant when the job runs without one" do
    company = create(:company, name: "SimpleDrive")
    bill = within_tenant(company) do
      school = School.create!(name: "St. Stephen's School", lat: 1.31, lng: 103.92)
      SchoolBill.create!(school:, kind: "period", status: "issued", number: "INV-1", payer: "family", period_label: "Term 1", issued_on: Date.current,
                         due_on: Date.current + 14, subtotal: 100, total: 100, bill_to: "Tan Family", bill_to_email: "rachel.tan@gmail.com")
    end
    within_tenant(company) { SchoolMailer.bill(bill).deliver_later }
    expect(ActsAsTenant.current_tenant).to be_nil
    perform_enqueued_jobs
    expect(ActionMailer::Base.deliveries.sole.subject).to start_with("School bus bill INV-1")
  end
end
