# RouteChangeTellJob (every minute), company by company in its tenant and time zone:
# - changes whose time to tell has come (Tell);
# - from 5 PM, changes that start tomorrow: a driver told earlier who has not tapped Got It, and was not called by the office,
#   is reminded once; a driver who has the run now but was never told gets the change.
# An error in one company is reported and does not stop the others. Returns how many changes were sent or reminded.
module RouteChanges
  class SendDue < ApplicationService
    def initialize(now: Time.current)
      @now = now
    end

    def call
      Company.active.where(id: companies).sum { send_for(it) }
    end

    private

    # Two days either side: "tomorrow" is the company's own.
    def companies
      ActsAsTenant.without_tenant do
        RouteChange.due(@now).distinct.pluck(:company_id) | reminders(@now.to_date - 1..@now.to_date + 2).distinct.pluck(:company_id)
      end
    end

    def reminders(dates) = RouteChange.to_remind.where(from_on: dates)

    def send_for(company)
      ConvoyApp::Parents.within(company) { Tell.call(ids: RouteChange.due(@now).pluck(:id), now: @now).size + remind }
    rescue StandardError => e
      raise if Rails.env.test?

      Rails.error.report(e, handled: true, context: { source: "route_changes", company_id: company.id })
      0
    end

    def remind
      now = @now.in_time_zone
      return 0 if now < now.beginning_of_day + REMIND_AT

      RouteChange.transaction do
        changes = reminders(now.to_date + 1).order(:id).lock("FOR UPDATE SKIP LOCKED").includes(trip: :trip_revisions, school_route: { plan: :school }).to_a
        people = Hash.new { |h, k| h[k] = [] }
        changes.each { |change| unseen(change, now).each { |member, told| people[member] << told } }
        RouteChange.where(id: changes.map(&:id)).update_all(reminded_at: @now) if changes.any? # rubocop:disable Rails/SkipsModelValidations
        people.each { |member, told| RouteChanges.notify_driver(member, told, "route_reminder") }
        people.values.flatten.map { it.change.id }.uniq.size
      end
    end

    # [[member, Tell::Told], ...]
    def unseen(change, now)
      return [] if change.trip&.discarded?

      rows = change.trips.index_by(&:member)
      items = Diff.call(change.base, change.shape_now).items
      Audience.new(change, now: @now).drivers.filter_map do |member, run|
        row = rows[member]
        next if run.date != change.from_on || row&.knows? || (row&.sent_at && row.sent_at >= now.beginning_of_day + REMIND_AT) || items.empty?

        RouteChanges.mark_told(change, member, run, @now) unless row
        [ member, Tell::Told.new(change:, items:, run:) ]
      end
    end
  end
end
