# Convoy OS › Route Changes (V9-D2; prototype rcDlgVals): what changes, and each driver's first run with it: Seen, Told or Not Seen. Opened from
# the bell, Live Ops and School Live Ops. trips[].trip_id = the run id (what `told` takes).
#   state  seen (Got It: seen_at) | told (Mark as Told: told_at, told_by) | not_seen | waiting (the driver is sent it at tell_driver_at)
#   late   listed now as not seen (NotSeen); can_tell: Mark as Told may be used on it
module RouteChanges
  class Dialog
    Row = Data.define(:member, :run, :mark, :late)

    def initialize(change, now: Time.current)
      @change = change
      @now = now
    end

    def rows
      @rows ||= day ? of_day : []
    end

    # user_can: the user may mark as told (policy).
    def call(user_can:)
      list = rows
      { id: @change.id, title: @change.title, from: day&.date || @change.from_on, one_day: @change.one_day, client: @change.client_info,
        by: @change.created_by && { id: @change.created_by.id, name: @change.created_by.shown_name }, at: @change.driver_sent_at || @change.created_at,
        tell_driver_at: @change.tell_driver_at, summary: RouteChangeText.summary(@change.items, people: school? ? "student" : "passenger"),
        changes: RouteChangeText.lines(@change.items), trips: list.map { row(it, user_can) }, late: list.count(&:late) }
    end

    private

    def day
      return @day if defined?(@day)

      # A change still to be sent: the same first day, for the office only.
      @day = @change.driver_waiting? ? waiting_day : FirstDays.call(RouteChange.where(id: @change.id), @change.first_day_range).first
    end

    def waiting_day
      runs = Audience.new(@change, now: @now).runs
      runs.any? ? FirstDays::Day.new(changes: [ @change ], date: runs.first.date, runs:) : nil
    end

    def of_day
      late = @change.driver_waiting? || @now < day.chase_from ? [] : NotSeen.late_runs(day, @now)
      day.members.map do |member, runs|
        run = NotSeen.first_run(day, runs)
        Row.new(member:, run:, mark: day.row(member), late: late.include?(run))
      end
    end

    def row(row, user_can)
      state = state_of(row.mark)
      run = row.run
      { trip_id: run.id, date: run.date, start_time: run.start_time_hm, trip_label: run.trip_label,
        driver: run.decorate.driver_info&.slice(:kind, :id, :name, :phone), plate: run.vehicle&.plate, state:,
        seen_at: row.mark&.seen_at, told_at: row.mark&.told_at, told_by: row.mark&.told_by&.then { { id: it.id, name: it.shown_name } },
        late: row.late, can_tell: user_can && state == "not_seen" }
    end

    def state_of(mark)
      if mark&.seen_at then "seen" elsif mark&.told_at then "told" else @change.driver_waiting? ? "waiting" : "not_seen" end
    end

    def school? = @change.school_route_id.present? || @change.trip.school_run?
  end
end
