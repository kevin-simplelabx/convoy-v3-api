# Ask My Parent (Convoy App child mode, WIP D3b): a signed-in child asks, in the morning, not to take today's afternoon bus.
# Written by ConvoyApp::Child::AskParent with an alert to the parents; while the ask is open a parent may set today's
# afternoon Bus Not Required until the bus leaves school (Q17 = a, Parents::Absences). A Bus Not Required entry that covers
# that afternoon answers it (SchoolRiderAbsence after commit → ConvoyApp::Alerts::Children.parent_ok): answered_at + the
# entry, and the child's "said OK" notification. Household data like ChildSession (not TenantScoped: the child's own calls
# run without a company tenant); company_id says whose school / rider it is.
# == Schema Information
#
# Table name: child_skip_requests
# Database name: primary
#
#  id                      :bigint           not null, primary key
#  answered_at             :datetime
#  date                    :date             not null
#  reason                  :string           not null
#  rid                     :string           not null
#  session                 :string           default("pm"), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  company_id              :bigint           not null
#  dependant_id            :bigint           not null
#  school_id               :bigint           not null
#  school_rider_absence_id :bigint
#
# Indexes
#
#  index_child_skip_requests_on_dependant_id_and_date_and_session  (dependant_id,date,session) UNIQUE
#  index_child_skip_requests_on_school_id_and_rid_and_date         (school_id,rid,date)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id) ON DELETE => cascade
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => cascade
#  fk_rails_...  (school_id => schools.id) ON DELETE => cascade
#  fk_rails_...  (school_rider_absence_id => school_rider_absences.id) ON DELETE => nullify
#
class ChildSkipRequest < ApplicationRecord
  audited associated_with: :dependant
  REASONS = { "family" => "Going home with family", "activity" => "After-school activity", "unwell" => "Not feeling well",
              "other" => "Something else" }.freeze

  belongs_to :dependant
  belongs_to :company
  belongs_to :school
  belongs_to :school_rider_absence, optional: true

  validates :rid, :date, presence: true
  validates :session, inclusion: { in: %w[pm] }
  validates :reason, inclusion: { in: REASONS.keys }

  scope :open, -> { where(answered_at: nil) }

  def reason_label = REASONS[reason]
end
