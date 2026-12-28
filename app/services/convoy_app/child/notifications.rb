# The child's bell (V2 `kidNotif`): the last 7 days, newest first, group today / earlier (company time), unread count; tapping
# opens `target` (watch_live, home, stops). Opening the list marks them read (POST read_all).
module ConvoyApp
  module Child
    class Notifications < ApplicationService
      EMPTY = "No notifications yet. When your bus is coming, late or changed, you will see it here.".freeze
      KEPT = "Notifications are kept for 7 days.".freeze

      def initialize(session:)
        @child = session.dependant
      end

      def call
        rows = scope.includes(:company).newest.limit(100).to_a
        { data: rows.map { json(it) }, meta: { unread: scope.unread.count, empty_text: EMPTY, kept_text: KEPT } }
      end

      def read_all(now: Time.current) = scope.unread.update_all(read_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations

      private

      def scope = ChildNotification.kept.where(dependant_id: @child.id)

      def json(n)
        today = Time.zone.today
        { id: n.id, kind: n.kind, icon: n.icon, tone: n.tone, title: n.title, body: n.body, at: n.created_at,
          group: n.created_at.in_time_zone.to_date == today ? "today" : "earlier", read: n.read_at.present?, target: n.target }
      end
    end
  end
end
