# A parent's Report an Issue from the Convoy App (Contact page): the child, the trip (Pick-up, Drop-off, Other), what
# happened (7 categories), details, one optional photo; code IS-0001 per company. Sent to the company that runs the
# child's bus; no Convoy OS screen yet (decision R22, backlog).
# == Schema Information
#
# Table name: app_issue_reports
# Database name: primary
#
#  id               :bigint           not null, primary key
#  category         :string           not null
#  child_name       :string           not null
#  code             :string           not null
#  details          :text             not null
#  photo            :string
#  reported_by_name :string           not null
#  rid              :string
#  trip             :string           not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  app_account_id   :bigint
#  company_id       :bigint           not null
#  dependant_id     :bigint
#  household_id     :bigint
#  school_id        :bigint
#
# Indexes
#
#  index_app_issue_reports_on_app_account_id             (app_account_id)
#  index_app_issue_reports_on_company_id_and_code        (company_id,code) UNIQUE
#  index_app_issue_reports_on_company_id_and_created_at  (company_id,created_at)
#  index_app_issue_reports_on_dependant_id               (dependant_id)
#  index_app_issue_reports_on_household_id               (household_id)
#  index_app_issue_reports_on_school_id                  (school_id)
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => nullify
#  fk_rails_...  (household_id => households.id) ON DELETE => nullify
#  fk_rails_...  (school_id => schools.id) ON DELETE => nullify
#
class AppIssueReport < ApplicationRecord
  include TenantScoped
  audited

  CATEGORIES = { "late" => "Bus was late", "no_show" => "Bus did not come", "missed_stop" => "Missed my stop",
                 "conduct" => "Driver or attendant conduct", "safety" => "Safety concern", "lost_item" => "Lost item",
                 "other" => "Other" }.freeze
  TRIPS = { "am" => "Pick-up", "pm" => "Drop-off", "other" => "Other" }.freeze

  mount_uploader :photo, ImageUploader

  belongs_to :school, optional: true
  belongs_to :household, optional: true
  belongs_to :dependant, optional: true
  belongs_to :app_account, optional: true

  validates :code, :child_name, :reported_by_name, presence: true
  validates :details, presence: true, length: { maximum: 2000 }
  validates :trip, inclusion: { in: TRIPS.keys }
  validates :category, inclusion: { in: CATEGORIES.keys }

  def self.next_code = "IS-#{CompanySequence.next!('app_issue').to_s.rjust(4, '0')}"

  def category_label = CATEGORIES[category]
  def trip_label = TRIPS[trip]
end
