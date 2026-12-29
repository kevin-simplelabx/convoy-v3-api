# V9-R2 data step (migration 20261228160300, `rake trip_revisions:fill`): the stored future runs of the current company
# whose digest matched the generator before the revision was in it get the new digest. Nothing else changes (no
# lock_version, no bell). A run that did not match before is left for Sync. Safe to run twice. Returns how many were written.
module TripRevisions
  class Digests < ApplicationService
    def call
      from = Date.current
      to = Occurrences::Sync.horizon
      ctx = Calendars::Context.for(ActsAsTenant.current_tenant, from:, to:)
      generator = Occurrences::Generator.new(context: ctx, fleet: Occurrences::Fleet.new, replacements: Occurrences::ReplacementIndex.new(from, to))
      count = 0
      Trip.with_discarded.includes(*Occurrences::Sync::TRIP_INCLUDES).find_each do |trip|
        existing = TripOccurrence.where(trip_id: trip.id, date: from..to).index_by(&:identity)
        generator.rows(trip, [ from, trip.starts_on ].max, to, existing:).each do |row|
          occ = existing[row.identity]
          next if occ.nil? || occ.source_digest != row.digest_without_revision

          TripOccurrence.where(id: occ.id, date: occ.date).update_all(source_digest: row.digest, lock_version: Arel.sql("lock_version")) # rubocop:disable Rails/SkipsModelValidations
          count += 1
        end
      end
      count
    end
  end
end
