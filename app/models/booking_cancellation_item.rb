# One trip of a booking cancellation (V3 F1): a copy of what it was (date, pick-up time, label, from / to, price incl. GST)
# and the fee as measured then: the policy fee and tier, whether it was confirmed (not confirmed: free), and once done the
# final fee (the cancellation's total split over its trips). A postpaid item with a final fee is billed on Client
# Invoices (ClientInvoices::Billable) once, through client_invoice_line_runs.
# == Schema Information
#
# Table name: booking_cancellation_items
# Database name: primary
#
#  id                      :bigint           not null, primary key
#  confirmed               :boolean          default(TRUE), not null
#  dropoff                 :string
#  final_fee               :decimal(12, 2)
#  label                   :string
#  pickup                  :string
#  policy_fee              :decimal(12, 2)   default(0.0), not null
#  price                   :decimal(12, 2)   default(0.0), not null
#  start_time              :integer          not null
#  tier_text               :string
#  trip_date               :date             not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  booking_cancellation_id :bigint           not null
#  booking_trip_id         :bigint           not null
#  company_id              :bigint           not null
#
# Indexes
#
#  index_booking_cancellation_items_fees                (trip_date) WHERE (final_fee > (0)::numeric)
#  index_booking_cancellation_items_on_booking_trip_id  (booking_trip_id)
#  index_booking_cancellation_items_on_company_id       (company_id)
#  index_booking_cancellation_items_unique              (booking_cancellation_id,booking_trip_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (booking_cancellation_id => booking_cancellations.id) ON DELETE => cascade
#  fk_rails_...  (booking_trip_id => booking_trips.id) ON DELETE => cascade
#  fk_rails_...  (company_id => companies.id)
#
class BookingCancellationItem < ApplicationRecord
  include TenantScoped
  include MinuteTime

  belongs_to :cancellation, class_name: "BookingCancellation", foreign_key: :booking_cancellation_id, inverse_of: :items
  belongs_to :booking_trip

  minute_time :start_time

  def fee_line = Cancellations.fee_line(trip_date, start_time, tier_text)
end
