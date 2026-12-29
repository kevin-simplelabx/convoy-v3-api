# What a route has from a date on goes with it to its copy when the plan is split on that date (Plans::ApplyChange#split), so the
# people and the money do not notice the split. Each record is on one route only, for its own dates:
# - cover buses (school_route_replacements): one across the date is cut, the old route keeps the days before it; later ones move;
# - the cover of a single run, set on the Scheduler (replacements): moves;
# - Route Charges: the one in force is copied, later ones move (a route's charge counts only while its plan is in use);
# - the runs not started yet (trip_occurrences): move, so a run keeps its id and what was changed by hand on it (bus, time, cancelled,
#   notes). A run that started stays with the route it was driven on; Occurrences::Sync does not make it a second time.
# - bus change notices still to be sent: follow the runs.
module Plans
  class CarryRoute < ApplicationService
    def initialize(old, copy, date, now: Time.current)
      @old = old
      @copy = copy
      @date = date
      @now = now
    end

    def call
      covers
      charges
      Replacement.where(school_route_id: @old.id, run_date: @date..).find_each { it.update!(school_route: @copy) }
      runs = TripOccurrence.where(school_route_id: @old.id, date: @date.., started_at: nil).where(starts_at: @now..)
      runs.where.not(status: "removed").update_all(school_route_id: @copy.id, updated_at: @now)
      BusChangeNotice.pending.where(school_route_id: @old.id, effective_from: @date..).update_all(school_route_id: @copy.id, updated_at: @now)
    end

    private

    def covers
      @old.replacements.where(ends_on: @date..).find_each do |cover|
        next cover.update!(route: @copy) if cover.starts_on >= @date

        rest = cover.dup
        rest.assign_attributes(route: @copy, starts_on: @date)
        cover.update!(ends_on: @date - 1)
        rest.save!
      end
    end

    def charges
      list = @old.charges.to_a
      now = RouteCharges.on(@old, @date)
      if now && now.starts_on < @date
        copy = now.dup
        copy.update!(school_route: @copy, carried_from: now)
      end
      list.select { it.starts_on >= @date }.each { it.update!(school_route: @copy) }
    end
  end
end
