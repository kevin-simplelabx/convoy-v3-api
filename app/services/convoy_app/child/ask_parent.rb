# Ask My Parent (V2 `v.kidHome` After school card, `askSend`; WIP D3b, Q17 = a since 2026-11-30): in the morning a signed-in
# child asks not to take today's afternoon bus. Saves a ChildSkipRequest and alerts the parents (ChildLogin.managers), as
# the HTML: "To confirm, set Bus Not Required for Ethan this afternoon". The child cannot set Bus Not Required; the parents
# may, for that afternoon only, past the 20:00 cut-off, until the bus leaves school (AskParent.answerable, used by
# Parents::Absences). A Bus Not Required entry for that afternoon (whoever sets it) answers the request:
# Alerts::Children.parent_ok.
#   AskParent.call(session:, reason:) → the After school card's ask (AskParent.card)
#   422 closed (not in the morning of a day with an afternoon bus) · not_required (already off that bus) · already_asked
module ConvoyApp
  module Child
    class AskParent < ApplicationService
      def initialize(session:, reason:, now: Time.current)
        @child = session.dependant
        @reason = reason.to_s
        @now = now
      end

      def call
        unless ChildSkipRequest::REASONS.key?(@reason)
          raise Error.new("Choose a reason", field_code: "not_in_list", field: :reason, details: { reason: [ "is not one of #{ChildSkipRequest::REASONS.keys.join(', ')}" ] })
        end

        Child.with_ride(@child) do |ride, company|
          shown, after = Leg.upcoming(ride, now: @now)
          raise Error.new("You can ask in the morning, for this afternoon's bus", code: "closed") unless AskParent.open_for?(shown, after)
          raise Error.new("Your parent already told the bus you are not riding this afternoon", code: "not_required") if after.not_required?

          parents = Child.parents(@child)
          ChildSkipRequest.transaction do
            req = ChildSkipRequest.create!(dependant: @child, company:, school: ride.school, rid: ride.rider.rid, date: after.date, session: "pm", reason: @reason)
            alert(req, after, parents)
          end
          AskParent.card(@child, after, parents)
        end || raise(Error.new("You can ask in the morning, for this afternoon's bus", code: "closed"))
      rescue ActiveRecord::RecordNotUnique
        raise Error.new("You already asked your parent about this afternoon", code: "already_asked")
      end

      # The afternoon leg a parent may still set Bus Not Required for today, past the cut-off: the child asked (open request) and
      # the bus has not left school (the driver started the run, or the planned leaving time passed, whichever comes first).
      # Inside the rider's company. nil otherwise.
      def self.answerable(dependant, school, now: Time.current)
        today = now.to_date
        return unless ChildSkipRequest.open.exists?(dependant_id: dependant.id, school_id: school.id, date: today, session: "pm")

        fr = FamilyRider.find_by(dependant_id: dependant.id, school_id: school.id) or return
        leg = Leg.new(Parents::Ride.new(dependant, fr, today:), "pm", today, now:).presence or return
        return if leg.occ&.started_at || leg.finished? || leg.planned_leave.nil? || now >= leg.planned_leave

        leg
      end

      # Shown leg = today's morning and the leg after it = the same day's afternoon (the HTML's After school card).
      def self.open_for?(shown, after) = shown&.am? && shown.today? && after.present? && !after.am? && after.date == shown.date

      # The ask on the After school card: { open, reasons, asked: { reason, label, at, answered, text } | nil }.
      def self.card(child, after, parents)
        req = ChildSkipRequest.includes(school_rider_absence: :app_account).find_by(dependant_id: child.id, date: after.date, session: "pm")
        asked = req && { reason: req.reason, label: req.reason_label, at: req.created_at.iso8601, answered: req.answered_at.present?,
                         text: req.answered_at ? ok_texts(req.school_rider_absence).then { |t, b| "#{t}: #{b.sub(/\A./, &:downcase)}" } : asked_text(req, parents) }
        { open: req.nil? && !after.not_required?, reasons: ChildSkipRequest::REASONS.map { |v, l| { value: v, label: l } }, asked: }
      end

      def self.asked_text(req, parents)
        who = Child.and_list(Child.first_names(parents)).presence || "your parent"
        "You asked #{who}: not taking the afternoon bus (#{req.reason_label.downcase}). They decide and tell the bus."
      end

      # [title, body] of the answer: the parent who set Bus Not Required in the app by name, else the office set it after a call.
      def self.ok_texts(absence)
        name = absence&.app_account&.first_name.presence
        return [ "#{name} said OK", "No afternoon bus for you today. #{name} told the bus." ] if name

        [ "Your parent said OK", "No afternoon bus for you today. The bus company has been told." ]
      end

      private

      # The HTML's wording, plus until when; a tap opens the child's Bus Not Required page.
      def alert(req, leg, parents)
        first = @child.first_name
        Alerts.write(Alerts.rows_for(parents.map(&:app_account_id), kind: "child_skip_request", title: "#{first} asked to skip the afternoon bus today",
                                                                    body: "Reason: #{req.reason_label}. To confirm, set Bus Not Required for #{first} this afternoon " \
                                                                          "(before the bus leaves school at #{leg.hm(leg.planned_leave)}).",
                                                                    company_id: req.company_id, dependant_id: @child.id, occurrence_id: leg.occ&.id,
                                                                    occurrence_date: leg.occ && leg.date, target: "bus_not_required", target_id: @child.id,
                                                                    dedupe_key: "child_skip:#{req.id}"))
      end
    end
  end
end
