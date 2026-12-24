# A user's own Dashboard layout: pages [{ name, items: [{ widget, x, y, cols, rows }] }] (8-column grid, up to 6 pages).
# pages NULL = the cards follow the user's role (Dashboard::Roles); period NULL = the role's period. It always wins over
# the role's layout; Reset deletes it.
# == Schema Information
#
# Table name: dashboard_layouts
# Database name: primary
#
#  id         :bigint           not null, primary key
#  page       :integer          default(0), not null
#  pages      :jsonb
#  period     :string
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  company_id :bigint           not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_dashboard_layouts_on_user_id_and_company_id  (user_id,company_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (user_id => users.id)
#
class DashboardLayout < ApplicationRecord
  include TenantScoped
  include DashboardPages

  belongs_to :user

  validates :period, inclusion: { in: Dashboard::Widgets::PERIODS }, allow_nil: true
  validates :page, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :pages_shape, unless: -> { pages.nil? }

  # Only the period or the open page picked: the cards keep following the role (V7-C2).
  def follows_role? = pages.nil?
end
