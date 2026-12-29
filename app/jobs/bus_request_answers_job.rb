# Works out the stored bus answers of a school's open requests again where the request or the plan in use changed
# (BusRequests::BusAnswers, V9-R7). Queued by a request that changed, a plan change written to the runs, a list that found
# old answers and every morning; it only works on the stale ones, so queueing it too often costs little.
class BusRequestAnswersJob < ApplicationJob
  queue_as :default

  WAITING = 1.minute

  # One waiting job per school: saves close together (Accept many) queue it once.
  def self.later(school_id)
    perform_later(school_id) if Rails.cache.write(key(school_id), true, unless_exist: true, expires_in: WAITING)
  end

  def self.key(school_id) = "bus_request_answers/#{school_id}"

  def perform(school_id)
    Rails.cache.delete(self.class.key(school_id)) # a change from here on queues another one
    school = School.unscoped.find_by(id: school_id) or return
    ActsAsTenant.with_tenant(school.company) { Time.use_zone(school.company.timezone) { BusRequests::BusAnswers.new(school).refresh_pending } }
  end
end
