# A run billed on an invoice line: a Scheduler run, a booking cancellation fee or a booking trip (pay before the trip). `active` is false once the invoice is void, so the run can be billed again.
# == Schema Information
#
# Table name: client_invoice_line_runs
# Database name: primary
#
#  id                           :bigint           not null, primary key
#  active                       :boolean          default(TRUE), not null
#  amount                       :decimal(12, 2)   not null
#  cancelled_hours_before       :integer
#  fee_text                     :string
#  occurrence_date              :date
#  split_share                  :boolean          default(FALSE), not null
#  start_time                   :integer
#  trip_label                   :string
#  waive_reason                 :text
#  waived                       :boolean          default(FALSE), not null
#  waived_at                    :datetime
#  created_at                   :datetime         not null
#  updated_at                   :datetime         not null
#  booking_cancellation_item_id :bigint
#  booking_trip_id              :bigint
#  client_id                    :bigint           not null
#  client_invoice_line_id       :bigint           not null
#  occurrence_id                :bigint
#  waived_by_id                 :bigint
#
# Indexes
#
#  index_client_invoice_line_runs_billed_once                (occurrence_id,occurrence_date,client_id) UNIQUE WHERE active
#  index_client_invoice_line_runs_fee_billed_once            (booking_cancellation_item_id) UNIQUE WHERE active
#  index_client_invoice_line_runs_on_client_id               (client_id)
#  index_client_invoice_line_runs_on_client_invoice_line_id  (client_invoice_line_id)
#  index_client_invoice_line_runs_on_waived_by_id            (waived_by_id)
#  index_client_invoice_line_runs_trip_billed_once           (booking_trip_id) UNIQUE WHERE active
#
# Foreign Keys
#
#  fk_rails_...  (booking_cancellation_item_id => booking_cancellation_items.id)
#  fk_rails_...  (booking_trip_id => booking_trips.id)
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (client_invoice_line_id => client_invoice_lines.id)
#  fk_rails_...  (waived_by_id => users.id)
#
class ClientInvoiceLineRun < ApplicationRecord
  belongs_to :line, class_name: "ClientInvoiceLine", foreign_key: :client_invoice_line_id, inverse_of: :runs
  # A cancellation fee from a booking (V3 F1) instead of a Scheduler run.
  belongs_to :booking_cancellation_item, optional: true
  # A booking trip billed before the trip (V3 F2).
  belongs_to :booking_trip, optional: true
  belongs_to :waived_by, class_name: "User", optional: true
  # V7-R1: the party billed (the invoice's client): a run is billed once per party (index billed_once).
  belongs_to :client

  before_validation { self.client_id ||= line&.client_invoice&.client_id }
end
