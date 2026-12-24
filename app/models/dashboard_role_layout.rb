# A company's own Dashboard start for a role (V7-C2): saved from View As > Customise by someone with the Users
# permission. Without a row the role starts from config/presets/dashboard_roles.yml. pages = layout snapshot, the same
# shape as DashboardLayout#pages. A person's own layout always wins over it.
# == Schema Information
#
# Table name: dashboard_role_layouts
# Database name: primary
#
#  id            :bigint           not null, primary key
#  pages         :jsonb            not null
#  period        :string           not null
#  role          :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  company_id    :bigint           not null
#  updated_by_id :bigint
#
# Indexes
#
#  index_dashboard_role_layouts_on_company_id_and_role  (company_id,role) UNIQUE
#  index_dashboard_role_layouts_on_updated_by_id        (updated_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (updated_by_id => users.id) ON DELETE => nullify
#
class DashboardRoleLayout < ApplicationRecord
  include TenantScoped
  include DashboardPages

  audited

  belongs_to :updated_by, class_name: "User", optional: true

  validates :role, inclusion: { in: Dashboard::Roles::VIEWABLE }, uniqueness: { scope: :company_id }
  validates :period, inclusion: { in: Dashboard::Widgets::PERIODS }
  validate :pages_shape
end
