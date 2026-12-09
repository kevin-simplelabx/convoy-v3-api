# == Schema Information
#
# Table name: invoice_log_items
# Database name: primary
#
#  id                      :bigint           not null, primary key
#  amount                  :decimal(12, 2)
#  done_at                 :datetime
#  kind                    :string           not null
#  lines                   :text             default([]), not null, is an Array
#  note                    :text
#  reference               :string
#  status                  :string           default("open"), not null
#  sub                     :string
#  title                   :string           not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#  booking_cancellation_id :bigint
#  booking_id              :bigint
#  client_id               :bigint
#  client_invoice_id       :bigint
#  company_id              :bigint           not null
#  created_by_id           :bigint
#  done_by_id              :bigint
#
# Indexes
#
#  index_invoice_log_items_on_booking_cancellation_id  (booking_cancellation_id)
#  index_invoice_log_items_on_booking_id               (booking_id)
#  index_invoice_log_items_on_client_id                (client_id)
#  index_invoice_log_items_on_client_invoice_id        (client_invoice_id) UNIQUE WHERE (client_invoice_id IS NOT NULL)
#  index_invoice_log_items_on_company_status           (company_id,status,created_at)
#  index_invoice_log_items_on_created_by_id            (created_by_id)
#  index_invoice_log_items_on_done_by_id               (done_by_id)
#
# Foreign Keys
#
#  fk_rails_...  (booking_cancellation_id => booking_cancellations.id)
#  fk_rails_...  (booking_id => bookings.id)
#  fk_rails_...  (client_id => clients.id)
#  fk_rails_...  (client_invoice_id => client_invoices.id)
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (created_by_id => users.id)
#  fk_rails_...  (done_by_id => users.id)
#
# Finance > Invoice Log (V3 F3): one change finance must make in their own accounting software (Manual invoicing): a new
# invoice, a credit note, a cancellation fee invoice, a refund or another change, with what to put on it and the amount.
# An item that stands for an invoice keeps Convoy's record of it (client_invoice, status todo) so payment status works;
# Mark Done puts the number from their software on that record (→ issued). Open items stay after switching to Convoy
# Invoices until they are ticked off.
class InvoiceLogItem < ApplicationRecord
  include TenantScoped
  audited

  KINDS = { "invoice" => "New Invoice", "credit_note" => "Credit Note", "fee_invoice" => "Cancellation Fee Invoice", "refund" => "Refund",
            "other" => "Change" }.freeze

  belongs_to :client, optional: true
  belongs_to :booking, optional: true
  belongs_to :client_invoice, optional: true, inverse_of: :log_item
  belongs_to :booking_cancellation, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :done_by, class_name: "User", optional: true

  enum :kind, KINDS.keys.index_by(&:itself), validate: true
  enum :status, { open: "open", done: "done" }, validate: true

  validates :title, presence: true

  # The Mark Done dialog's field label.
  def reference_label
    case kind
    when "invoice", "fee_invoice" then "Invoice Number in Your Software"
    when "credit_note" then "Credit Note Number"
    else "Reference"
    end
  end

  # Mark Done needs the number when it puts it on Convoy's record of an invoice / credit note.
  def needs_number? = client_invoice_id.present? && %w[invoice credit_note fee_invoice].include?(kind)
end
