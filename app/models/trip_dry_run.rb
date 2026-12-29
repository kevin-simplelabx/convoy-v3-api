# == Schema Information
#
# Table name: trip_dry_runs
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  briefed_at         :datetime
#  done_at            :datetime
#  due_at             :datetime
#  goal               :string           default("learn"), not null
#  note               :text
#  photo_mode         :string           default("missing"), not null
#  results_updated_at :datetime
#  times_used_at      :datetime
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_id         :bigint           not null
#  created_by_id      :bigint
#  driver_id          :bigint
#  source_trip_id     :bigint
#  trip_id            :bigint           not null
#
# Indexes
#
#  index_trip_dry_runs_on_company_id_and_due_at  (company_id,due_at)
#  index_trip_dry_runs_on_created_by_id          (created_by_id)
#  index_trip_dry_runs_on_driver_id              (driver_id)
#  index_trip_dry_runs_on_source_trip_id         (source_trip_id)
#  index_trip_dry_runs_on_trip_id                (trip_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (driver_id => drivers.id)
#  fk_rails_...  (source_trip_id => trips.id)
#  fk_rails_...  (trip_id => trips.id)
#
# A Dry Run's own details (V4-D1), one per trip of kind dry_run: what it is for, which stops get a photo, the deadline
# the driver works to (the card still sits at the trip's start time) and the note to the driver. The Driver app's
# briefing / done times and the results' last update are filled by the Driver app (V4-D2).
class TripDryRun < ApplicationRecord
  include TenantScoped
  audited associated_with: :trip

  # Main Purpose: Learn the Route (photos, where to wait, notes) or Record the Times (drive at the real pace).
  GOALS = { "learn" => "Learn the Route", "time" => "Record the Times" }.freeze
  # Stop Photos: stops with no photo yet / every stop / none. Waypoints are never asked.
  PHOTO_MODES = { "missing" => "Stops with no photo", "all" => "Every stop", "none" => "No photos" }.freeze
  NOTE_MAX = 1000

  belongs_to :trip, inverse_of: :dry_run
  # The trip it was made from (nil for New Trip > Dry Run, or when that trip is gone for good).
  belongs_to :source_trip, class_name: "Trip", optional: true
  belongs_to :driver, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :photos, -> { with_attached_photo }, class_name: "DryRunPhoto", dependent: :destroy, inverse_of: :trip_dry_run
  has_many :stop_results, class_name: "DryRunStop", dependent: :destroy, inverse_of: :trip_dry_run

  enum :goal, GOALS.keys.index_by(&:itself), prefix: :goal, validate: true
  enum :photo_mode, PHOTO_MODES.keys.index_by(&:itself), prefix: :photos, validate: true

  normalizes :note, with: ->(v) { v.to_s.strip.presence }

  validates :note, length: { maximum: NOTE_MAX }
  validate :due_ahead, if: -> { due_at && due_at_changed? }

  def goal_name = GOALS[goal]

  # Flags the trip's own stops asked for a photo: every stop but waypoints (all), those that have no photo of their own
  # and none at the stop they were copied from (missing), or none. Done once the trip and its stops are saved.
  def ask_photos!
    stops = trip.stops.includes(:photos, source_line: { rows: %i[photos trip_revision] }).to_a
    asked = stops.select { |s| ask?(s) }.map(&:id)
    TripStop.where(trip_id: trip_id).where.not(id: asked).where(photo_asked: true).update_all(photo_asked: false)
    TripStop.where(id: asked, photo_asked: false).update_all(photo_asked: true)
  end

  private

  def ask?(stop)
    return false if photos_none? || stop.waypoint?
    return true if photos_all?

    stop.photos.empty? && (stop.source_stop.nil? || stop.source_stop.photos.empty?)
  end

  def due_ahead
    errors.add(:due_at, "The dry run is due in the past. Pick a later date and time") if due_at <= Time.current
  end
end
