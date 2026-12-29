# == Schema Information
#
# Table name: tracking_links
# Database name: primary
#
#  id                :bigint           not null, primary key
#  expires_at        :datetime
#  route_line        :text
#  route_line_digest :string
#  run_date          :date
#  scope             :string           default("run"), not null
#  slot_no           :integer          default(1), not null
#  snapshot          :jsonb
#  token             :string           not null
#  turned_off_at     :timestamptz
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  company_id        :bigint           not null
#  created_by_id     :bigint
#  trip_id           :bigint           not null
#  trip_run_id       :bigint
#
# Indexes
#
#  index_tracking_links_on_company_id     (company_id)
#  index_tracking_links_on_created_by_id  (created_by_id)
#  index_tracking_links_on_token          (token) UNIQUE
#  index_tracking_links_on_trip_id        (trip_id)
#  index_tracking_links_on_trip_run_id    (trip_run_id)
#  index_tracking_links_one_per_run       (trip_id,run_date,trip_run_id,slot_no) UNIQUE
#  index_tracking_links_one_series        (trip_id,trip_run_id,slot_no) UNIQUE NULLS NOT DISTINCT WHERE (((scope)::text = 'series'::text) AND (turned_off_at IS NULL))
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (trip_id => trips.id)
#  fk_rails_...  (trip_run_id => trip_run_lines.id)
#
# Two kinds (scope):
# - run: Share Tracking Link, a public page for one run from a snapshot taken when shared; closes 24 hours after the run ends.
# - series (V6-D1): School Run Parent Tracking Link, one link for every run of a recurring School Run trip × slot. Valid
#   until the trip's last date (or a year after it was shared when the trip never ends), worked out on read; Turn Off
#   stops it at once (sharing again makes a new token). The page reads today's run and live GPS, never a snapshot, and keeps
#   only a road line (route_line, redone when the stop points change: route_line_digest).
class TrackingLink < ApplicationRecord
  include TenantScoped
  include PointsAtTripLine

  OPEN_AFTER_END = 24.hours
  SERIES_DAYS = 365
  KEPT_AFTER_CLOSE = 7.days

  enum :scope, { run: "run", series: "series" }, prefix: :scope, validate: true

  belongs_to :trip
  points_at_trip_run optional: true
  belongs_to :created_by, class_name: "User", optional: true

  has_secure_token :token, length: 24

  validates :run_date, :expires_at, :snapshot, presence: true, if: :scope_run?

  scope :open_at, ->(t) { where("expires_at > ?", t) }
  scope :series_on, -> { scope_series.where(turned_off_at: nil) }

  # The series link of a run's trip × slot that is still on, else nil.
  def self.series_for(occ) = series_on.find_by(trip_id: occ.trip_id, trip_run_id: occ.trip_run_id, slot_no: occ.slot_no)

  # A series link: the last date it works (in the company's time zone).
  def valid_until = trip.last_date || ((created_at || Time.current).in_time_zone(company.timezone).to_date + SERIES_DAYS)

  def open?(now = Time.current)
    return expires_at > now if scope_run?

    turned_off_at.nil? && !trip.discarded? && now.in_time_zone(company.timezone).to_date <= valid_until
  end

  def turn_off! = update!(turned_off_at: Time.current)
end
