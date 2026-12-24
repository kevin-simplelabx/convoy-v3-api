# V8-B6: a client can send many POs, so the PO lives only on bookings and invoices. Invoices already made keep theirs.
# Client ignores the column (ignored_columns) before it is dropped.
class RemoveDefaultPoFromClients < ActiveRecord::Migration[8.1]
  def change
    safety_assured { remove_column :clients, :default_po, :string }
  end
end
