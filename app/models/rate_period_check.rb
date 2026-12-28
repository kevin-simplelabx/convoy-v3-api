# An overlap of two periods of a rate plan or a rate card that someone has looked at (Use / Keep in Priority and Coverage):
# `used_period` is above `other_period`. It counts while `signature` (the days and times of both) is still the same.
# == Schema Information
#
# Table name: rate_period_checks
# Database name: primary
#
#  id              :bigint           not null, primary key
#  checked_at      :datetime         not null
#  owner_type      :string           not null
#  signature       :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  checked_by_id   :bigint
#  company_id      :bigint           not null
#  other_period_id :bigint           not null
#  owner_id        :bigint           not null
#  used_period_id  :bigint           not null
#
# Indexes
#
#  index_rate_period_checks_on_checked_by_id  (checked_by_id)
#  index_rate_period_checks_on_company_id     (company_id)
#  index_rate_period_checks_unique            (owner_type,owner_id,used_period_id,other_period_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (checked_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#
class RatePeriodCheck < ApplicationRecord
  include TenantScoped

  belongs_to :owner, polymorphic: true
  belongs_to :checked_by, class_name: "User", optional: true

  validates :signature, presence: true
end
