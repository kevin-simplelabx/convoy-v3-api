# Someone chased the client for a booking's money (V3 F4): how, what happened, and optionally the date to follow up again.
# A record of who chased whom: never edited or deleted. The latest next_on is the booking's follow-up date
# (bookings.follow_up_on, set by BookingFollowUps::Create).
# == Schema Information
#
# Table name: booking_follow_ups
# Database name: primary
#
#  id         :bigint           not null, primary key
#  by_name    :string
#  how        :string           not null
#  next_on    :date
#  note       :text             not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  booking_id :bigint           not null
#  by_id      :bigint
#  company_id :bigint           not null
#
# Indexes
#
#  index_booking_follow_ups_on_booking_order  (booking_id,created_at,id)
#  index_booking_follow_ups_on_by_id          (by_id)
#  index_booking_follow_ups_on_company_id     (company_id)
#
# Foreign Keys
#
#  fk_rails_...  (booking_id => bookings.id)
#  fk_rails_...  (by_id => users.id)
#  fk_rails_...  (company_id => companies.id)
#
class BookingFollowUp < ApplicationRecord
  include TenantScoped
  audited associated_with: :booking

  HOWS = { "call" => "Called", "email" => "Emailed", "wa" => "WhatsApp", "meet" => "Met" }.freeze
  ICONS = { "call" => "call", "email" => "mail", "wa" => "chat", "meet" => "groups" }.freeze

  belongs_to :booking, inverse_of: :follow_ups
  belongs_to :by, class_name: "User", optional: true

  normalizes :note, with: ->(v) { v.to_s.strip.presence }

  validates :how, inclusion: { in: HOWS.keys }
  validates :note, presence: { message: "Write what happened in the follow-up" }
  validate :next_on_not_past, on: :create

  before_update { throw :abort }
  before_destroy { throw :abort }

  def how_label = HOWS.fetch(how)
  def author = by&.shown_name || by_name

  private

  def next_on_not_past
    errors.add(:next_on, "Pick today or a later date to follow up again") if next_on && next_on < Date.current
  end
end
