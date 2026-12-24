# One-off (V8-R6, migration 20261225100000): writes trip_occurrences.usual_start_time on the stored runs of the current
# company, past and future, from what the generators say for each run (matched by identity). A future run whose digest
# matched the generator before the new column gets the new digest, so occurrences:verify still says all match and nothing
# else changes (no lock_version, no bell). Runs the generators no longer make (removed, a day the trip no longer runs)
# take start_time - shift_minutes. Safe to run twice. Returns { generated:, fallback: } row counts.
module Occurrences
  class UsualStartBackfill < ApplicationService
    def call
      stored = TripOccurrence.where(usual_start_time: nil)
      return { generated: 0, fallback: 0 } unless stored.exists?

      from, to = stored.pick(Arel.sql("MIN(date)"), Arel.sql("MAX(date)"))
      ctx = Calendars::Context.for(ActsAsTenant.current_tenant, from:, to:)
      index = ReplacementIndex.new(from, to)
      gen = Generator.new(context: ctx, fleet: Fleet.new, replacements: index)
      route_gen = RouteGenerator.new(context: ctx, fleet: Fleet.new, replacements: index)
      generated = 0
      Trip.with_discarded.includes(*Sync::TRIP_INCLUDES).where(id: stored.select(:trip_id)).find_each do |trip|
        generated += write(stored.where(trip_id: trip.id)) { |existing| gen.rows(trip, from, to, existing:) }
      end
      SchoolRoute.includes(*Sync::ROUTE_INCLUDES).where(id: stored.select(:school_route_id)).find_each do |route|
        generated += write(stored.where(school_route_id: route.id)) { |existing| route_gen.rows(route, from, to, existing:) }
      end
      { generated:, fallback: stored.update_all("usual_start_time = start_time - shift_minutes") } # rubocop:disable Rails/SkipsModelValidations
    end

    private

    def write(scope)
      existing = scope.to_a.index_by(&:identity)
      count = 0
      yield(existing).each do |row|
        occ = existing[row.identity] or next
        attrs = { usual_start_time: row.usual_start_time }
        attrs[:source_digest] = row.digest if occ.source_digest.present? && occ.source_digest == digest_before(row)
        # Same lock_version: only the new column (update_all counts it up by itself unless it is given).
        TripOccurrence.where(id: occ.id, date: occ.date).update_all(attrs.merge(lock_version: Arel.sql("lock_version"))) # rubocop:disable Rails/SkipsModelValidations
        count += 1
      end
      count
    end

    # The digest the row had before usual_start_time was in it.
    def digest_before(row)
      Digest::MD5.hexdigest(row.to_h.except(:trip_id, :school_route_id, :date, :trip_run_id, :slot_no, :part, :usual_start_time).to_json)
    end
  end
end
