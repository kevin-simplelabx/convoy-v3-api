# A driver knows a change: Got It in the Driver app (seen_at, their phone's time) or Mark as Told by the office (told_at, told_by). Kept
# per driver of the trip, the first time only. It covers the edits of the same first day made before it too (the driver saw them all at
# once), never a later one. Inside the caller's transaction and lock on the change.
module RouteChanges
  module Knows
    module_function

    # at: the phone's time; not before the driver was sent it, not in the future.
    def seen!(change, member, run, at:)
      write(change, member, run) { |row| row.seen_at ||= at.clamp(row.sent_at || change.created_at, Time.current) }
    end

    def told!(change, member, run, by:)
      write(change, member, run) { |row| row.assign_attributes(told_at: Time.current, told_by: by) unless row.knows? }
    end

    def write(change, member, run)
      day = FirstDays.call(RouteChange.where(change.slice(:trip_id, :school_route_id)).where(id: ..change.id), change.first_day_range).find { it.id == change.id }
      (day&.changes || [ change ]).each do |c|
        row = RouteChangeTrip.find_or_initialize_by(route_change_id: c.id, **{ driver_id: nil, operator_driver_id: nil }.merge(member))
        row.assign_attributes(company_id: c.company_id, occurrence_id: run.id, occurrence_date: run.date) if row.new_record?
        yield row
        row.save!
      end
    end
  end
end
