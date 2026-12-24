# BusChangeNoticesJob (every minute), company by company in its tenant and time zone: Send Later notices whose hour has come are
# sent (By Admin), and Keep Pending ones whose first changed run starts within 1 hour are sent by Convoy (auto). Everything due
# for a company goes out together (one message per person). A notice whose run is already over is closed (Deliver). An error
# in one company is reported and does not stop the others. Returns how many were sent.
module BusChangeNotices
  class SendDue < ApplicationService
    def initialize(now: Time.current)
      @now = now
    end

    def call
      companies = ActsAsTenant.without_tenant { due.distinct.pluck(:company_id) }
      Company.active.where(id: companies).sum { send_for(it) }
    end

    private

    def due
      BusChangeNotice.pending.where(send_at: ..@now).or(BusChangeNotice.pending.where(send_at: nil, first_run_at: ..(@now + ASK_FROM)))
    end

    def send_for(company)
      ConvoyApp::Parents.within(company) { Deliver.call(ids: due.pluck(:id), now: @now).count(&:sent?) }
    rescue StandardError => e
      Rails.error.report(e, handled: true, context: { source: "bus_change_notices", company_id: company.id })
      0
    end
  end
end
