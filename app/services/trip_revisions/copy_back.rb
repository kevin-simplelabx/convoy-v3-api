# The way back from V9-R2 step 1 (`rake trip_revisions:copy_back`): writes each trip's revision into the old columns of `trips`,
# so the version before can run again. Only while every trip has one revision: after the first change From a Date or for One Day
# there is no old shape to go back to, and it stops. Returns how many trips were written.
module TripRevisions
  class CopyBack < ApplicationService
    def call
      many = TripRevision.unscoped.group(:trip_id).having("COUNT(*) > 1").pluck(:trip_id)
      raise Error, "#{many.size} trips have more than one revision (first: #{many.first(5).join(', ')}), so there is no way back" if many.any?

      set = TripRevision::COLUMNS.map { "#{it} = r.#{it}" }.join(", ")
      ApplicationRecord.connection.exec_update("UPDATE trips t SET #{set} FROM trip_revisions r WHERE r.trip_id = t.id")
    end
  end
end
