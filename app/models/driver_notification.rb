# One line on the Driver app's bell for a driver at a company: a trip given to them (run_assigned), moved or put on
# another bus (run_changed), moved for one date by the office (time_changed, V5-A2), given to another driver (run_unassigned), cancelled by the office (trip.cancelled) or back on (trip.restored, V8-A3), no longer planned
# (run_removed), a bus to take over (vehicle_switch, older lines), a default vehicle set in Convoy OS (vehicle_assigned, first_vehicle = the driver's first), a notice from the office (notice), a connection request from a company (connection_request, on the
# pending record; the text becomes the outcome once answered, see DriverApp::ConnectionRequests) or the Welcome at sign-up
# (welcome: belongs to the driver account, no company). Unread until opened; an
# Acknowledge notice until acknowledged. pushed_at: when it reached the driver's phone as a push (Push::DriverNotifications).
# == Schema Information
#
# Table name: driver_notifications
# Database name: primary
#
#  id                 :bigint           not null, primary key
#  body               :string
#  first_vehicle      :boolean          default(FALSE), not null
#  kind               :string           not null
#  occurrence_date    :date
#  params             :jsonb            not null
#  pushed_at          :datetime
#  read_at            :datetime
#  text_key           :string
#  title              :string
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  company_id         :bigint
#  driver_account_id  :bigint
#  driver_id          :bigint
#  driver_notice_id   :bigint
#  occurrence_id      :bigint
#  operator_driver_id :bigint
#  vehicle_id         :bigint
#
# Indexes
#
#  idx_on_operator_driver_id_created_at_0144cf6d7d                 (operator_driver_id,created_at) WHERE (operator_driver_id IS NOT NULL)
#  index_driver_notifications_on_driver_account_id_and_created_at  (driver_account_id,created_at) WHERE (driver_account_id IS NOT NULL)
#  index_driver_notifications_on_driver_id_and_created_at          (driver_id,created_at) WHERE (driver_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (driver_account_id => driver_accounts.id) ON DELETE => cascade
#  fk_rails_...  (driver_id => drivers.id) ON DELETE => cascade
#  fk_rails_...  (driver_notice_id => driver_notices.id) ON DELETE => cascade
#  fk_rails_...  (operator_driver_id => operator_drivers.id) ON DELETE => cascade
#  fk_rails_...  (vehicle_id => vehicles.id) ON DELETE => nullify
#
class DriverNotification < ApplicationRecord
  include TenantScoped
  include RenderedText

  TEXTS = NotificationTexts::Driver

  KINDS = %w[run_assigned run_changed run_unassigned trip.cancelled trip.restored run_removed time_changed route.changed route.changed_now vehicle_switch vehicle_assigned notice connection_request welcome].freeze
  # Shown whichever company is picked (even none): the driver's requests and Welcome.
  ACCOUNT_KINDS = %w[connection_request welcome].freeze

  belongs_to :driver_account, optional: true
  belongs_to :driver, optional: true
  belongs_to :operator_driver, optional: true
  belongs_to :vehicle, optional: true
  belongs_to :notice, class_name: "DriverNotice", foreign_key: :driver_notice_id, optional: true

  validates :kind, inclusion: { in: KINDS }

  # The driver's bell refreshes (Realtime) and the phone gets a push; RunNotifications#flush reports its bulk insert itself.
  after_create_commit do
    Realtime.notifications_changed([ { driver_id:, operator_driver_id:, driver_account_id: } ])
    Push.later("driver", id) unless kind == "welcome" # the driver is in the app when it is made
  end

  scope :for_member, ->(m) { where(m.is_a?(OperatorDriver) ? { operator_driver_id: m.id } : { driver_id: m.id }) }
  scope :unread, -> { where(read_at: nil) }

  # The lines shown to an account whichever company is picked: its requests (any company, answered ones too) and Welcome.
  def self.account_lines(account)
    ActsAsTenant.without_tenant do
      own = where(driver_id: Driver.unscoped.where(driver_account_id: account.id).select(:id))
      managed = where(operator_driver_id: OperatorDriver.unscoped.where(driver_account_id: account.id).select(:id))
      unscoped.where(kind: ACCOUNT_KINDS).merge(own.or(managed).or(where(driver_account_id: account.id)))
    end
  end

  def company_optional? = driver_account_id.present?

  # { driver_id: } or { operator_driver_id: } for a membership.
  def self.member_key(m) = m.is_a?(OperatorDriver) ? { operator_driver_id: m.id } : { driver_id: m.id }
end
