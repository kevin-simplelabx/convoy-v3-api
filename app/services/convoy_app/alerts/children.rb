# The signed-in children's bells (child_notifications, WIP D3a): only about the child's own bus, for children with a child
# session. Rows are unique per child + dedupe key, so a writer may run again without repeating one; new rows go to the
# child's socket (notifications_changed) and phone (Push::ChildAlerts, by the Account switches and quiet time).
#   runs(built, kids)   from Alerts::SchoolRuns (same SchoolLive::Run, one pass): near (am, 10 min), at_stop (am), late (5 min,
#                       then every 5 more), change_today (different bus / relief driver, from 1 hour before the child's stop)
#   notice(notice, kids) from Alerts::Notices: a School Bus notice for the child's school / route
#   ChildComingUp       a change on the child's next leg (this afternoon / tomorrow morning)
#   parent_ok(absence)  a Bus Not Required entry answered the child's Ask My Parent (SchoolRiderAbsence after commit)
module ConvoyApp
  module Alerts
    module Children
      COLUMNS = { text_key: nil, params: {}, company_id: nil, notice_id: nil, occurrence_id: nil, occurrence_date: nil, target: nil }.freeze
      LEAD = 1.hour

      module_function

      # Inserts the rows (dependant_id, kind, dedupe_key, text_key + params (NotificationTexts::Child) + COLUMNS); returns how many were new. push: false = bell only.
      def write(rows, push: true)
        rows = rows.uniq { [ it[:dependant_id], it[:dedupe_key] ] }
        return 0 if rows.empty?

        written = ChildNotification.insert_all(rows.map { COLUMNS.merge(it) }, unique_by: %i[dependant_id dedupe_key], returning: %i[id dependant_id])
        Realtime.child_notifications_changed(written.rows.map(&:last))
        Push.later("child", written.rows.map(&:first)) if push
        written.length
      end

      # Dependant ids with a child session, of these kids.
      def signed_in(dependant_ids) = ChildSession.where(dependant_id: dependant_ids.uniq).pluck(:dependant_id).to_set

      # built: [[occ, SchoolLive::Run, school]]; kids: { [school_id, rid] => Alerts::Kid }.
      def runs(built, kids, now:)
        on = signed_in(kids.values.map { it.dependant.id })
        return 0 if on.empty?

        write(built.flat_map do |occ, run, school|
          next [] if run.done?

          run.riders.flat_map do |r|
            kid = kids[[ school.id, r[:rid] ]]
            next [] unless kid && on.include?(kid.dependant.id) && r[:status] != "not_required"

            stop = run.stops[r[:stop][:index]]
            ctx = { occ:, run:, dep: kid.dependant, stop:, status: r[:status], now: }
            [ near(**ctx), at_stop(**ctx), late(**ctx), change_today(**ctx) ].compact
          end
        end)
      end

      def notice(notice, kids, company)
        on = signed_in(kids.map { it.dependant.id })
        write(kids.select { on.include?(it.dependant.id) }.map do |kid|
          { dependant_id: kid.dependant.id, company_id: company.id, notice_id: notice.id, kind: "notice",
            text_key: "notice", params: { company: company.name, text: notice.message }, target: "home", dedupe_key: "notice:#{notice.id}" }
        end, push: notice.push?)
      end

      # The open Ask My Parent requests this entry answers (same school, rider, day; covers the afternoon) → answered + "said OK".
      def parent_ok(absence, now: Time.current)
        return 0 unless absence.covers?("pm")

        reqs = ChildSkipRequest.open.where(school_id: absence.school_id, rid: absence.rid, date: absence.date, session: "pm").to_a
        return 0 if reqs.empty?

        params = Child::AskParent.ok_params(absence)
        ChildSkipRequest.where(id: reqs.map(&:id)).update_all(answered_at: now, school_rider_absence_id: absence.id, updated_at: now)
        write(reqs.map do |req|
          { dependant_id: req.dependant_id, company_id: req.company_id, kind: "parent_ok", text_key: "parent_ok", params:,
            target: "home", dedupe_key: "parent_ok:#{req.id}" }
        end)
      end

      def base(occ, dep) = { dependant_id: dep.id, company_id: occ.company_id, occurrence_id: occ.id, occurrence_date: occ.date }

      def bus(occ, stop) = { stop: stop[:name], route: occ.school_route.label, plate: occ.vehicle&.plate }

      def near(occ:, run:, dep:, stop:, status:, now:)
        return unless run.am? && status == "waiting" && !stop[:reached] && SchoolLeg.near?(run, stop, now)

        mins = [ ((run.expected_at(stop) - now) / 60.0).ceil, 1 ].max
        base(occ, dep).merge(kind: "near", text_key: "near", params: bus(occ, stop).merge(minutes: mins),
                             target: "watch_live", dedupe_key: "near:#{occ.id}:#{occ.date}")
      end

      def at_stop(occ:, run:, dep:, stop:, status:, now:)
        return unless run.am? && status == "waiting" && stop[:reached] && !stop[:left]

        base(occ, dep).merge(kind: "at_stop", text_key: "at_stop", params: bus(occ, stop),
                             target: "watch_live", dedupe_key: "at_stop:#{occ.id}:#{occ.date}")
      end

      def late(occ:, run:, dep:, stop:, status:, now:)
        late = run.late_minutes
        return unless run.running? && !stop[:reached] && late >= SchoolRuns::LATE_STEP

        step = late / SchoolRuns::LATE_STEP * SchoolRuns::LATE_STEP
        base(occ, dep).merge(kind: "late", text_key: "late",
                             params: { minutes: late, session: run.am? ? "am" : "pm", at: NotificationTexts.minutes(run.expected_at(stop)) }, target: "home",
                             dedupe_key: "late:#{occ.id}:#{occ.date}:#{step}")
      end

      def change_today(occ:, run:, dep:, stop:, status:, now:)
        return if stop[:planned_at] && now < stop[:planned_at] - LEAD

        route = occ.school_route
        text = SchoolLeg.change_text("Today", vehicle: occ.vehicle, regular: SchoolLeg.regular(route, occ.date), relief: SchoolLeg.relief(occ),
                                              original: SchoolLeg.original_driver(occ))
        return unless text

        base(occ, dep).merge(kind: "change_today", text_key: "change_today", params: { text: }, target: "home",
                             dedupe_key: "change:#{occ.id}:#{occ.date}:#{occ.vehicle_id}:#{occ.driver_id || occ.operator_driver_id}")
      end
    end
  end
end
