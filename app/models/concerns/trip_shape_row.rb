# A row inside a trip's revision (stop, timing, leg, vehicle slot, requirement, run group, price cell). It keeps `trip_id`
# too, so "any stop of this trip at site X", purge and audits need no join. `trip` gives the trip as this revision says it
# is (Trip#on_revision). Built through the revision, or with `trip:` alone (then the revision that trip object reads).
module TripShapeRow
  extend ActiveSupport::Concern

  included do
    belongs_to :trip, optional: true
    belongs_to :trip_revision, class_name: "TripRevision", foreign_key: :trip_revision_id
    before_validation :take_trip
    before_save :take_trip
  end

  def trip = trip_revision ? trip_revision.trip : super

  def trip=(value)
    super
    self.trip_revision ||= value&.trip_revision
  end

  private

  def take_trip
    return unless trip_revision

    self.trip_id = trip_revision.trip_id
    self.company_id ||= trip_revision.company_id
  end
end
