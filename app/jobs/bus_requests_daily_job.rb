# Every morning: confirmed changes of service and address reach the rider records on their dates, and renewed riders
# move to their new level, for every company; then the bus answers of open requests are looked at again (another day,
# another plan in use).
class BusRequestsDailyJob < ApplicationJob
  queue_as :default

  def perform
    Company.active.find_each do |c|
      ActsAsTenant.with_tenant(c) do
        Time.use_zone(c.timezone) { BusRequests::RiderSync.call }
        BusRequest.where(status: BusRequests::BusAnswers::PENDING).distinct.pluck(:school_id).each { BusRequestAnswersJob.later(it) }
      end
    end
  end
end
