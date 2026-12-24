# One booking email (V8-R4), written by Bookings::Emails when it queues the mail (status queued) and stamped by the
# mailer once delivered: sent (sent_at, message_id) or filtered (MailGuard dropped it on staging). kind = the email's
# number (e9 update, e10 approval, e11 bus / driver change after Bus Details, e14 / e15 cancellation, e17 Bus Details);
# variant = its version (E9 received | confirmed | changed | declined | cancelled, E14 requested | cancelled).
# E17 is once per run (unique index); E11 follows a change only on a run whose E17 went out.
# == Schema Information
#
# Table name: booking_email_deliveries
# Database name: primary
#
#  id              :bigint           not null, primary key
#  kind            :string           not null
#  occurrence_date :date
#  recipient_email :string           not null
#  sent_at         :timestamptz
#  status          :string           default("queued"), not null
#  variant         :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  booking_id      :bigint           not null
#  booking_trip_id :bigint
#  company_id      :bigint           not null
#  message_id      :string
#  occurrence_id   :bigint
#
# Indexes
#
#  index_booking_email_deliveries_bus_details_once        (occurrence_id,occurrence_date) UNIQUE WHERE ((kind)::text = 'e17'::text)
#  index_booking_email_deliveries_on_booking_id_and_kind  (booking_id,kind)
#  index_booking_email_deliveries_on_booking_trip_id      (booking_trip_id) WHERE (booking_trip_id IS NOT NULL)
#  index_booking_email_deliveries_on_company_id           (company_id)
#  index_booking_email_deliveries_on_run                  (occurrence_id,occurrence_date,kind) WHERE (occurrence_id IS NOT NULL)
#
# Foreign Keys
#
#  fk_rails_...  (booking_id => bookings.id) ON DELETE => cascade
#  fk_rails_...  (booking_trip_id => booking_trips.id) ON DELETE => nullify
#  fk_rails_...  (company_id => companies.id)
#
class BookingEmailDelivery < ApplicationRecord
  include TenantScoped

  KINDS = %w[e9 e10 e11 e14 e15 e17].freeze
  STATUSES = %w[queued sent filtered].freeze

  belongs_to :booking
  belongs_to :booking_trip, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :recipient_email, presence: true

  scope :for_run, ->(occ) { where(occurrence_id: occ.id, occurrence_date: occ.date) }

  # Did the run get its Bus Details email (queued counts: it is on its way)?
  def self.bus_details_sent?(occ) = for_run(occ).exists?(kind: "e17")

  # [occurrence_id, occurrence_date] of the given runs that had their Bus Details email.
  def self.bus_details_runs(keys)
    return Set.new if keys.empty?

    where(kind: "e17", [ :occurrence_id, :occurrence_date ] => keys).pluck(:occurrence_id, :occurrence_date).to_set
  end

  # Called by the mailer after delivery (BookingEmailDelivery::Tracked); MailGuard may have dropped every recipient.
  def self.delivered(id, message)
    where(id:).update_all(status: message.perform_deliveries ? "sent" : "filtered", sent_at: Time.current,
                          message_id: message.message_id, updated_at: Time.current)
  end
end
