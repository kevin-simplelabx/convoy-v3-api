# A notification in the signed-in child's bell (Convoy App child mode, WIP D3a): only about the child's own bus. Written by
# ConvoyApp::Alerts::Children (from the School Bus run sweep, the coming-up check, school notices and the answer to Ask My
# Parent), shown for 7 days,
# pushed to the child's phone when its Account switch allows (Push::ChildAlerts).
# == Schema Information
#
# Table name: child_notifications
# Database name: primary
#
#  id              :bigint           not null, primary key
#  body            :string
#  dedupe_key      :string           not null
#  kind            :string           not null
#  occurrence_date :date
#  params          :jsonb            not null
#  pushed_at       :datetime
#  read_at         :datetime
#  target          :string
#  text_key        :string
#  title           :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  company_id      :bigint
#  dependant_id    :bigint           not null
#  notice_id       :bigint
#  occurrence_id   :bigint
#
# Indexes
#
#  index_child_notifications_on_company_id                   (company_id)
#  index_child_notifications_on_created_at                   (created_at)
#  index_child_notifications_on_dependant_id_and_created_at  (dependant_id,created_at)
#  index_child_notifications_on_dependant_id_and_dedupe_key  (dependant_id,dedupe_key) UNIQUE
#  index_child_notifications_on_notice_id                    (notice_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id) ON DELETE => cascade
#  fk_rails_...  (dependant_id => dependants.id) ON DELETE => cascade
#  fk_rails_...  (notice_id => notices.id) ON DELETE => nullify
#
class ChildNotification < ApplicationRecord
  include RenderedText

  TEXTS = NotificationTexts::Child
  # kind => [icon, tone, Account switch that allows the pop-up (nil = always)]. Tone: success (green), warning (orange), neutral.
  CATALOGUE = {
    "near" => [ "directions_bus", "success", :notify_near ],
    "at_stop" => [ "directions_bus", "success", :notify_near ],
    "late" => [ "schedule", "warning", :notify_changes ],
    "change_today" => [ "swap_horiz", "warning", :notify_changes ],
    "coming_up" => [ "event_upcoming", "warning", :notify_changes ],
    "notice" => [ "campaign", "neutral", nil ],
    "parent_ok" => [ "thumb_up", "success", nil ]
  }.freeze
  KINDS = CATALOGUE.keys.freeze
  # What a tap opens: watch_live (bus coming), home (a change, late), stops (My Stops).
  TARGETS = %w[watch_live home stops].freeze
  KEEP = 7.days

  belongs_to :dependant
  belongs_to :company, optional: true
  belongs_to :notice, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :target, inclusion: { in: TARGETS }, allow_nil: true
  validates :dedupe_key, presence: true

  scope :kept, -> { where(created_at: KEEP.ago..) }
  scope :unread, -> { where(read_at: nil) }
  scope :newest, -> { order(created_at: :desc, id: :desc) }

  def icon = CATALOGUE.dig(kind, 0)
  def tone = CATALOGUE.dig(kind, 1)
  def switch = CATALOGUE.dig(kind, 2)
end
