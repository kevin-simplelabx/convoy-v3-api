# Pushes the signed-in children's bell rows (child_notifications) to the child's phone (child_sessions.push_token) when the
# Account switch of that kind is on (Bus Is Coming: near / at_stop; Bus Changes: late / change_today / coming_up; notices
# always). In quiet time (21:00 until 45 minutes before the child's next morning pick-up, company time) the pop-up has no
# sound. The bell keeps every row either way. Times are in the company's Time Format (a child has no setting).
module Push
  class ChildAlerts < ApplicationService
    def initialize(ids:, now: Time.current)
      @ids = ids
      @now = now
    end

    def call
      alerts = ChildNotification.where(id: @ids, pushed_at: nil).includes(:company).to_a
      sessions = ChildSession.where(dependant_id: alerts.map(&:dependant_id).uniq).where.not(push_token: nil).includes(:dependant).index_by(&:dependant_id)
      quiet = {}
      pushed = alerts.select do |alert|
        s = sessions[alert.dependant_id]
        next false unless s && (alert.switch.nil? || s.public_send(alert.switch))

        silent = quiet.fetch(alert.dependant_id) { quiet[alert.dependant_id] = quiet?(s.dependant, alert.company) }
        title, body = alert.text
        Push.deliver(s, title:, body:, data: data(alert), silent:)
      end
      ChildNotification.where(id: pushed.map(&:id)).update_all(pushed_at: @now) if pushed.any? # rubocop:disable Rails/SkipsModelValidations
    end

    private

    def quiet?(child, company)
      pickup = ConvoyApp::Child.with_ride(child) { |ride, _| ride.place("am")&.dig(:stop)&.scheduled_time }
      zone = company&.timezone.presence || Time.zone
      ConvoyApp::Child.quiet?(ConvoyApp::Child.quiet_window(pickup), @now.in_time_zone(zone))
    end

    def data(alert) = { type: "child_alert", id: alert.id, kind: alert.kind, target: alert.target }
  end
end
