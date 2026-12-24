# Finance > Client Invoices list: invoices and credit notes by tab (drafts, in_log, unpaid, paid, void, credit_notes),
# narrowed by client and search, newest first; the counts are of every tab under the same client and search.
# BALANCE is ClientInvoice#balance in SQL (the specs keep the two in step).
class ClientInvoiceList
  PAID = <<~SQL.squish.freeze
    (SELECT COALESCE(SUM(p.amount), 0) FROM client_invoice_payments p WHERE p.client_invoice_id = client_invoices.id)
  SQL
  CREDITED = <<~SQL.squish.freeze
    (SELECT COALESCE(SUM(cn.total - cn.credit_applied), 0) FROM client_invoices cn
      WHERE cn.invoice_id = client_invoices.id AND cn.kind = 'credit_note' AND cn.status = 'issued')
  SQL
  BALANCE = "(client_invoices.total - #{PAID} - #{CREDITED})".freeze
  INVOICE = "client_invoices.kind = 'invoice'".freeze
  ISSUED = "#{INVOICE} AND client_invoices.status = 'issued'".freeze

  TABS = ListTabs.new({
    "drafts" => "client_invoices.status = 'draft'",
    "in_log" => "#{INVOICE} AND client_invoices.status = 'todo'",
    "unpaid" => "#{ISSUED} AND #{BALANCE} > 0",
    "paid" => "#{ISSUED} AND #{BALANCE} <= 0",
    "void" => "#{INVOICE} AND client_invoices.status = 'void'",
    "credit_notes" => "client_invoices.kind = 'credit_note'"
  })

  attr_reader :tab

  def initialize(params = {})
    @tab = TABS.key(params[:tab])
    @client_id = params[:client_id].presence
    @q = params[:q].presence
  end

  def rows
    TABS.filter(filtered, @tab)
        .includes(:client, :invoice, :payments, :credit_notes)
        .order(Arel.sql("COALESCE(client_invoices.issued_on, client_invoices.created_at::date) DESC"), id: :desc)
  end

  def counts = TABS.counts(filtered)

  private

  def filtered
    scope = ClientInvoice.all
    scope = scope.where(client_id: @client_id) if @client_id
    scope = scope.where("number ILIKE :q OR bill_to_name ILIKE :q", q: "%#{ClientInvoice.sanitize_sql_like(@q)}%") if @q
    scope
  end
end
