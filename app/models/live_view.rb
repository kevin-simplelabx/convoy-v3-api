# == Schema Information
#
# Table name: live_views
# Database name: primary
#
#  id            :bigint           not null, primary key
#  lock_version  :integer          default(0), not null
#  name          :string           not null
#  share         :string           default("me"), not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  client_id     :bigint           not null
#  company_id    :bigint           not null
#  created_by_id :bigint
#
# Indexes
#
#  index_live_views_on_client_id      (client_id)
#  index_live_views_on_company_id     (company_id)
#  index_live_views_on_created_by_id  (created_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (client_id => clients.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id) ON DELETE => nullify
#
# A Live Ops view (V5-D1, Q10, Q10b): one corporate or school client watched today (Today > Right Now > Live Ops). Private
# (`me`, only its maker sees it) or shared with the company (`all`). Anyone who can see it may edit or delete it (the
# prototype's rule; audited, so the change shows). Name blank = the client's name. Deleting it removes only the view.
class LiveView < ApplicationRecord
  include TenantScoped
  audited

  SHARES = %w[me all].freeze
  MAX_NAME = 60

  belongs_to :client
  belongs_to :created_by, class_name: "User", optional: true

  normalizes :name, with: ->(v) { v.to_s.squish.presence }

  before_validation { self.name ||= client&.name&.squish&.first(MAX_NAME) }

  validates :name, presence: true, length: { maximum: MAX_NAME }
  validates :share, inclusion: { in: SHARES, message: "must be me or all" }
  validate :client_watchable

  # The views a user sees: every shared one and their own private ones.
  scope :visible_to, ->(user) { where(share: "all").or(where(created_by_id: user.id)) }

  def shared? = share == "all"

  private

  # Corporate and school clients only: not individuals, not transport companies (main contractors).
  def client_watchable
    return if client.nil?

    errors.add(:client, "must be one of your clients") if client.company_id != company_id || client.discarded?
    errors.add(:client, "must be a corporate or school client") if client.individual? || client.transport_company?
  end
end
