# == Schema Information
#
# Table name: school_rider_absences
# Database name: primary
#
#  id             :bigint           not null, primary key
#  date           :date             not null
#  note           :string
#  reason         :string           default("other"), not null
#  reported_by    :string
#  rid            :string           not null
#  trip           :string           default("both"), not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  app_account_id :bigint
#  company_id     :bigint           not null
#  school_id      :bigint           not null
#
# Indexes
#
#  index_school_rider_absences_on_app_account_id              (app_account_id)
#  index_school_rider_absences_on_company_id                  (company_id)
#  index_school_rider_absences_on_school_id                   (school_id)
#  index_school_rider_absences_on_school_id_and_date          (school_id,date)
#  index_school_rider_absences_on_school_id_and_rid_and_date  (school_id,rid,date) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (school_id => schools.id)
#
# A day a child does not need the school bus (Bus Not Required, from the Convoy App): the morning, afternoon or both trips.
# One row per (school, rid, date): a new entry for the same day replaces it. Set in the app by an adult of the Family
# (app_account, reported_by = their name; ConvoyApp::Parents::Absences), read by the Scheduler passengers, School Live
# Ops, the Client Portal, the Driver app and the Convoy App. It also answers a child's Ask My Parent (ChildSkipRequest).
class SchoolRiderAbsence < ApplicationRecord
  include TenantScoped
  audited associated_with: :school

  TRIPS = %w[am pm both].freeze
  REASONS = { "sick" => "Unwell", "leave" => "On leave", "away" => "Away", "own" => "Own transport", "parent" => "Parent picking up",
              "cca" => "CCA", "other" => nil }.freeze
  # What the Convoy App offers and how it names them (Sick / Away / Other; trips Both / Pick-up / Drop-off).
  APP_REASONS = { "sick" => "Sick", "away" => "Away", "other" => "Other" }.freeze
  APP_TRIPS = { "both" => "Pick-up and Drop-off", "am" => "Pick-up only", "pm" => "Drop-off only" }.freeze

  belongs_to :school
  belongs_to :app_account, optional: true

  validates :rid, :date, presence: true
  validates :trip, inclusion: { in: TRIPS }
  validates :reason, inclusion: { in: REASONS.keys }

  # A child's Ask My Parent for that afternoon is answered by this entry, whoever set it (the child gets "said OK").
  after_commit(on: %i[create update]) { ConvoyApp::Alerts.safely { ConvoyApp::Alerts::Children.parent_ok(self) } }

  # Does it cover a run of this session (am, pm, asa)? A CCA run counts as the afternoon.
  def covers?(session) = trip == "both" || trip == (session == "am" ? "am" : "pm")

  def reason_text = [ REASONS[reason], note.presence ].compact.join(". ").presence

  # The app's line: "Sick · Fever" (a reason the app does not offer keeps the office wording).
  def app_reason_text = [ APP_REASONS[reason] || REASONS[reason] || "Not required", note.presence ].compact.join(" · ")
end
