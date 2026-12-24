# Every 15 minutes: Bus Details (E17) for booking runs whose pick-up is within 24 hours (Bookings::BusEmails), company by
# company in its tenant and time zone. An error in one company is reported and does not stop the others.
class BookingBusDetailsJob < ApplicationJob
  queue_as :default

  def perform(now = Time.current)
    companies = ActsAsTenant.without_tenant { Bookings::BusEmails.due(now).distinct.pluck(:company_id) }
    Company.active.where(id: companies).sum do |company|
      ConvoyApp::Parents.within(company) { Bookings::BusEmails.send_due(now) }
    rescue StandardError => e
      Rails.error.report(e, handled: true, context: { source: "booking_bus_details", company_id: company.id })
      0
    end
  end
end
