# The documents lists, paged in SQL: School Finance > Documents (one school's invoices, credit / debit notes, receipts and
# operator Payment Vouchers) and Finance > Documents (company: also client invoices, credit notes and operator Payment
# Notices; School Bus types carry the Finance names). Every kind is a SELECT of the same few columns, joined by UNION ALL,
# so filter, order and page run in the database; only the page's rows are loaded in full (SchoolBills::Documents.rows /
# Finance::Documents.rows).
#
# Columns: dtype (the type), src (bill | doc | voucher | invoice | notice), id, number, date, school_id, school_name,
# to_name, payer_key (a family, "school", "operator:<id>" or none), payer_keys (a receipt shows under each payer it paid),
# search (the texts q is matched against).
class DocumentList
  SCHOOL_TYPES = { "inv" => "school_invoice", "cn" => "school_credit_note", "dn" => "debit_note", "rcp" => "receipt", "pv" => "payment_voucher" }.freeze
  PAYER = "CASE WHEN %<t>s.payer = 'school' THEN 'school' ELSE 'family:' || COALESCE(%<t>s.family_id::text, '') END".freeze

  # types: the keys the tabs use (school list: inv cn dn rcp pv; company list: invoice credit_note payment_notice …).
  def initialize(schools:, types:, company: false, type: nil, payer: nil, q: nil)
    @school_ids = schools.map(&:id).presence || [ 0 ]
    @company = company
    @types = types
    @type = Array(type).flat_map { it.to_s.split(",") }.map(&:strip).compact_blank.presence
    @payer = payer.presence
    @q = q.to_s.strip.presence
  end

  # The documents shown (a relation of the columns above, newest first), narrowed by type, payer and search.
  def rows
    scope = union
    scope = scope.where("docs.dtype IN (?)", @type) if @type
    scope = scope.where(":payer = ANY (docs.payer_keys)", payer: @payer) if @payer
    scope = scope.where(search_sql, like: "%#{SchoolDocument.sanitize_sql_like(@q)}%") if @q
    scope.order(Arel.sql("docs.date DESC NULLS LAST, docs.number DESC, docs.id DESC"))
  end

  # { type => documents of every filter } over the whole list (+ "all" when asked), one query.
  def counts(all: false)
    tabs = @types.index_with { "docs.dtype = #{SchoolDocument.connection.quote(it)}" }
    tabs = { "all" => "TRUE" }.merge(tabs) if all
    ListTabs.new(tabs).counts(union)
  end

  # Who a document can be filtered by (a family, the school, an operator), by name.
  def payers
    union.where("docs.payer_key IS NOT NULL").except(:select).select("DISTINCT ON (docs.payer_key) docs.payer_key AS key, docs.to_name AS name")
         .order("docs.payer_key").map { { key: it["key"], name: it["name"] } }.sort_by { it[:name].to_s }
  end

  private

  def search_sql
    ids = "EXISTS (SELECT 1 FROM unnest(docs.search) AS s(t) WHERE s.t ILIKE :like)"
    @company ? "#{ids} OR docs.school_name ILIKE :like" : ids
  end

  def union
    SchoolDocument.unscoped.from(Arel.sql("(#{sql}) AS docs")).select("docs.*")
  end

  def sql
    parts = [ bills, notes, vouchers ]
    parts += [ client_invoices, notices ] if @company
    parts.join(" UNION ALL ")
  end

  def type_name(key) = @company ? SCHOOL_TYPES.fetch(key) : key

  def q(value) = SchoolDocument.connection.quote(value)

  def tenant = ActsAsTenant.current_tenant.id

  def school_scope(table) = "#{table}.company_id = #{tenant.to_i} AND #{table}.school_id IN (#{@school_ids.map(&:to_i).join(',')})"

  def bills
    to = "COALESCE(NULLIF(b.bill_to, ''), f.name, s.name)"
    <<~SQL.squish
      SELECT #{q(type_name('inv'))} AS dtype, 'bill' AS src, b.id, b.number::text AS number, b.issued_on AS date, b.school_id, s.name::text AS school_name,
             #{to}::text AS to_name, #{format(PAYER, t: 'b')} AS payer_key, ARRAY[#{format(PAYER, t: 'b')}] AS payer_keys,
             ARRAY[b.number, #{to}]::text[] AS search
      FROM school_bills b JOIN schools s ON s.id = b.school_id LEFT JOIN families f ON f.id = b.family_id
      WHERE b.status = 'issued' AND #{school_scope('b')}
    SQL
  end

  def notes
    dtype = if @company
      "CASE d.doc_type #{%w[cn dn rcp].map { "WHEN #{q(it)} THEN #{q(type_name(it))}" }.join(' ')} END"
    else
      "d.doc_type"
    end
    paid_payers = "ARRAY(SELECT DISTINCT #{format(PAYER, t: 'pb')} FROM school_bill_payments p JOIN school_bills pb ON pb.id = p.school_bill_id WHERE p.receipt_id = d.id)"
    <<~SQL.squish
      SELECT #{dtype}::text AS dtype, 'doc' AS src, d.id, d.number::text AS number, d.issued_on AS date, d.school_id, s.name::text AS school_name,
             d.bill_to::text AS to_name, CASE WHEN d.doc_type = 'rcp' THEN NULL ELSE #{format(PAYER, t: 'd')} END AS payer_key,
             CASE WHEN d.doc_type = 'rcp' THEN #{paid_payers} ELSE ARRAY[#{format(PAYER, t: 'd')}] END AS payer_keys,
             ARRAY[d.number, d.bill_to, d.reason, d.reference]::text[] AS search
      FROM school_documents d JOIN schools s ON s.id = d.school_id
      WHERE #{school_scope('d')}
    SQL
  end

  def vouchers
    <<~SQL.squish
      SELECT #{q(type_name('pv'))} AS dtype, 'voucher' AS src, p.id, p.voucher_number::text AS number, p.voucher_on AS date, p.school_id, s.name::text AS school_name,
             o.name::text AS to_name, 'operator:' || p.operator_id AS payer_key, ARRAY['operator:' || p.operator_id] AS payer_keys,
             ARRAY[p.voucher_number, o.name, p.invoice_number]::text[] AS search
      FROM school_payouts p JOIN schools s ON s.id = p.school_id JOIN operators o ON o.id = p.operator_id
      WHERE p.voucher_number IS NOT NULL AND #{school_scope('p')}
    SQL
  end

  def client_invoices
    refs = "ARRAY(SELECT cp.reference FROM client_invoice_payments cp WHERE cp.client_invoice_id = i.id)"
    <<~SQL.squish
      SELECT i.kind::text AS dtype, 'invoice' AS src, i.id, i.number::text AS number, i.issued_on AS date, NULL::bigint AS school_id, NULL::text AS school_name,
             i.bill_to_name::text AS to_name, NULL::text AS payer_key, ARRAY[]::text[] AS payer_keys,
             ARRAY[i.number, i.bill_to_name, i.reason]::text[] || #{refs}::text[] AS search
      FROM client_invoices i WHERE i.company_id = #{tenant.to_i} AND i.number IS NOT NULL
    SQL
  end

  def notices
    refs = "ARRAY(SELECT pp.reference FROM operator_pay_payments pp WHERE pp.operator_pay_batch_operator_id = bo.id)"
    <<~SQL.squish
      SELECT 'payment_notice' AS dtype, 'notice' AS src, bo.id, bo.notice_number::text AS number, pb.pay_date AS date, NULL::bigint AS school_id, NULL::text AS school_name,
             o.name::text AS to_name, NULL::text AS payer_key, ARRAY[]::text[] AS payer_keys,
             ARRAY[bo.notice_number, o.name, pb.number]::text[] || #{refs}::text[] AS search
      FROM operator_pay_batch_operators bo JOIN operator_pay_batches pb ON pb.id = bo.operator_pay_batch_id JOIN operators o ON o.id = bo.operator_id
      WHERE bo.notice_number IS NOT NULL AND pb.company_id = #{tenant.to_i}
    SQL
  end
end
