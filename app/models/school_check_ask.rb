# == Schema Information
#
# Table name: school_check_asks
# Database name: primary
#
#  id              :bigint           not null, primary key
#  name            :string           not null
#  source          :string           default("Convoy app"), not null
#  created_at      :datetime         not null
#  app_account_id  :bigint
#  dependant_id    :bigint
#  household_id    :bigint
#  school_check_id :bigint           not null
#
# Indexes
#
#  index_school_check_asks_on_app_account_id                    (app_account_id)
#  index_school_check_asks_on_dependant_id                      (dependant_id)
#  index_school_check_asks_on_household_id                      (household_id)
#  index_school_check_asks_on_school_check_id_and_created_at    (school_check_id,created_at)
#  index_school_check_asks_on_school_check_id_and_dependant_id  (school_check_id,dependant_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (app_account_id => app_accounts.id) ON DELETE => nullify
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => nullify
#  fk_rails_...  (household_id => households.id) ON DELETE => nullify
#  fk_rails_...  (school_check_id => school_checks.id) ON DELETE => cascade
#
# One parent adding a child with a school name that is not on Convoy's list (Schools to Check › Added By): the name as typed,
# who, when, from where. Kept when the account, Family or child goes (ids nullified; the page then says "A parent").
class SchoolCheckAsk < ApplicationRecord
  belongs_to :school_check, counter_cache: :asks_count, inverse_of: :asks
  belongs_to :app_account, optional: true
  belongs_to :household, optional: true
  belongs_to :dependant, optional: true

  normalizes :name, with: ->(v) { v.to_s.squish }

  validates :name, presence: true, length: { maximum: 120 }

  def by_name = app_account&.display_name || "A parent"
end
