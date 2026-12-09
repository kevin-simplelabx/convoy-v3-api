# One mark made on a child during a run (the history behind occurrence_passengers, which keeps the current state): boarded,
# got off, not boarded, mark cleared or trip skipped, with the time, the point, how it was made and by whom. Bus Not Required
# from the Convoy App is not stored here: Occurrences::Passengers reads it from school_rider_absences.
# == Schema Information
#
# Table name: occurrence_passenger_events
# Database name: primary
#
#  id              :bigint           not null, primary key
#  at              :datetime         not null
#  by_name         :string
#  by_role         :string           default("driver"), not null
#  how             :string
#  kind            :string           not null
#  occurrence_date :date             not null
#  passenger_key   :string           not null
#  position        :integer
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint           not null
#  occurrence_id   :bigint           not null
#
# Indexes
#
#  index_occurrence_passenger_events_on_company_id  (company_id)
#  index_occurrence_passenger_events_on_run         (occurrence_id,occurrence_date,at)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#
class OccurrencePassengerEvent < ApplicationRecord
  include TenantScoped

  KINDS = %w[boarded alighted not_boarded cleared trip_skipped].freeze
  # scan = boarding pass, tick = ticked on the list, not_boarded = Marked not boarded, all = All boarded / All got off,
  # correction = Corrected in All passengers, trip_skipped = Skip Trip, office = the Scheduler's Passenger List.
  HOWS = %w[scan tick not_boarded all correction trip_skipped office].freeze
  ROLES = %w[driver attendant office].freeze

  belongs_to :occurrence, class_name: "TripOccurrence", foreign_key: %i[occurrence_id occurrence_date], primary_key: %i[id date],
                          inverse_of: :passenger_events

  validates :passenger_key, :at, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :how, inclusion: { in: HOWS }, allow_nil: true
  validates :by_role, inclusion: { in: ROLES }
end
