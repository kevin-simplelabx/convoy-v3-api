# What the driver recorded on one run at a leg before / after the stops (V8-R1): arrived, left, skipped (also counts as
# left), and for the bus attendant's pick-up whether they boarded. One row per run and leg kind; trip_leg_id is nullified
# when the trip's leg is removed later (the record stays). Written only by DriverApp::Drive (leg_* actions).
# == Schema Information
#
# Table name: occurrence_leg_events
# Database name: primary
#
#  id              :bigint           not null, primary key
#  arrived_at      :timestamptz
#  boarded         :boolean
#  boarded_at      :timestamptz
#  kind            :string           not null
#  left_at         :timestamptz
#  occurrence_date :date             not null
#  skipped_at      :timestamptz
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  occurrence_id   :bigint           not null
#  trip_leg_id     :bigint
#
# Indexes
#
#  index_occurrence_leg_events_not_boarded      (company_id,boarded_at) WHERE (boarded = false)
#  index_occurrence_leg_events_on_company_id    (company_id)
#  index_occurrence_leg_events_on_run_and_kind  (occurrence_id,occurrence_date,kind) UNIQUE
#  index_occurrence_leg_events_on_trip_leg_id   (trip_leg_id) WHERE (trip_leg_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_leg_id => trip_legs.id) ON DELETE => nullify
#
class OccurrenceLegEvent < ApplicationRecord
  include TenantScoped

  KINDS = TripLeg::KINDS.keys.freeze

  belongs_to :occurrence, class_name: "TripOccurrence", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                          inverse_of: :leg_events
  belongs_to :trip_leg, optional: true

  # The run's watchers and driver hear about it (Realtime).
  after_commit { Realtime.runs_changed([ { id: occurrence_id, date: occurrence_date } ]) }

  validates :kind, inclusion: { in: KINDS }

  # Left or skipped: the driver is done with this leg.
  def done? = left_at.present?
end
