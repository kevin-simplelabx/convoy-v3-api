# Set Up School Bus (V7-K1): how far a school's guided setup got, so it can be closed and carried on (Continue Setup).
# done_steps = answered with Next, saved_steps = written into the Year Setup tables (steps 3, 5 and 6 wait for the
# calendar). answers is the draft the screens fill in again; the settings themselves live in the Year Setup tables.
# == Schema Information
#
# Table name: school_setup_wizards
# Database name: primary
#
#  id               :bigint           not null, primary key
#  answers          :jsonb            not null
#  done_steps       :integer          default([]), not null, is an Array
#  finished_at      :datetime
#  hidden_at        :datetime
#  saved_steps      :integer          default([]), not null, is an Array
#  step             :integer          default(1), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  academic_year_id :bigint
#  company_id       :bigint           not null
#  school_id        :bigint           not null
#  started_by_id    :bigint
#  updated_by_id    :bigint
#
# Indexes
#
#  index_school_setup_wizards_on_academic_year_id  (academic_year_id)
#  index_school_setup_wizards_on_company_id        (company_id)
#  index_school_setup_wizards_on_school_id         (school_id) UNIQUE
#  index_school_setup_wizards_on_started_by_id     (started_by_id)
#  index_school_setup_wizards_on_updated_by_id     (updated_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (academic_year_id => academic_years.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (school_id => schools.id) ON DELETE => cascade
#  fk_rails_...  (started_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (updated_by_id => users.id) ON DELETE => nullify
#
class SchoolSetupWizard < ApplicationRecord
  include TenantScoped
  audited associated_with: :school

  STEPS = [ [ "school", "School" ], [ "calendar", "Calendar" ], [ "times", "School Times" ], [ "requirements", "Bus Requirements" ],
            [ "fares", "Fares" ], [ "sign_up", "Sign-up and Payment" ] ].freeze
  NUMBERS = (1..STEPS.size).to_a.freeze
  NEEDS_CALENDAR = [ 3, 5, 6 ].freeze

  belongs_to :school
  belongs_to :academic_year, optional: true
  belongs_to :started_by, class_name: "User", optional: true
  belongs_to :updated_by, class_name: "User", optional: true

  validates :step, inclusion: { in: 1..7 }

  scope :open, -> { where(finished_at: nil, hidden_at: nil) }

  def finished? = finished_at.present?
  def hidden? = hidden_at.present?
  def done?(n) = done_steps.include?(n)
  def saved?(n) = saved_steps.include?(n)
  def first_undone = NUMBERS.find { !done?(it) }

  # The strip on Schools and the School Bus Dashboard ("Setup of X is not finished", "n of 6 steps done").
  def progress = { step:, done: done_steps.size, total: STEPS.size, finished: finished?, hidden: hidden? }
end
