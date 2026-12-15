# BusChangeNoticesJob (every minute): pending notices whose first changed run starts within 1 hour are sent by Convoy (auto),
# company by company in its tenant and time zone. A notice whose run is already over is closed (Deliver). Returns how many
# were sent.
module BusChangeNotices
  class SendDue < ApplicationService
    def initialize(now: Time.current)
      @now = now
    end

    def call
      due = ActsAsTenant.without_tenant { BusChangeNotice.pending.where(first_run_at: ..(@now + ASK_FROM)).distinct.pluck(:company_id) }
      Company.active.where(id: due).sum do |company|
        ConvoyApp::Parents.within(company) do
          BusChangeNotice.pending.where(first_run_at: ..(@now + ASK_FROM)).includes(:trip, :from_vehicle, :to_vehicle).order(:first_run_at)
                         .count { Deliver.call(notice: it, as: "auto", now: @now)&.status == "auto" }
        end
      end
    end
  end
end
