# School Finance > Collections list: a school's issued bills (or, with schools:, those of several schools: Finance > School Bus
# Collections, which also searches the school's name), narrowed by billing period (of a year), status (Overdue
# includes part-paid bills past due) and search (number, bill to, code, lines), newest first, with the counts per status
# and the totals (Billed, Collected, Outstanding, Overdue, Credited) of the bills in the period.
# The status is SchoolBills::Calc's in SQL (the specs keep the two in step): it does not depend on the late fee, so only
# the late-fee money of the totals is worked out by Calc, over the overdue bills.
class SchoolBillList
  STATUSES = [ "Due", "Overdue", "Part Paid", "Paid", "Credited" ].freeze
  TABS = ListTabs.new({ "all" => "TRUE" }.merge(STATUSES.index_with { "state.status = '#{it}'" }))

  # pay.paid, waived.other / late, notes.credit / debit, sums.net, due.balance / overdue, state.status of each bill.
  MONEY = <<~SQL.squish.freeze
    CROSS JOIN LATERAL (
      SELECT COALESCE(SUM(amount), 0) AS paid FROM school_bill_payments
      WHERE school_bill_id = school_bills.id AND voided_at IS NULL) AS pay
    CROSS JOIN LATERAL (
      SELECT COALESCE(SUM(amount) FILTER (WHERE kind <> 'late'), 0) AS other, COALESCE(SUM(amount) FILTER (WHERE kind = 'late'), 0) AS late
      FROM school_bill_waivers WHERE school_bill_id = school_bills.id) AS waived
    CROSS JOIN LATERAL (
      SELECT COALESCE(SUM(total) FILTER (WHERE doc_type = 'cn' AND credit_use = 'reduce'), 0) AS credit,
             COALESCE(SUM(total) FILTER (WHERE doc_type = 'dn'), 0) AS debit
      FROM school_documents WHERE school_bill_id = school_bills.id AND voided_at IS NULL) AS notes
    CROSS JOIN LATERAL (SELECT GREATEST(school_bills.total + notes.debit - notes.credit - waived.other, 0) AS net) AS sums
    CROSS JOIN LATERAL (
      SELECT sums.net - pay.paid AS balance,
             (sums.net - pay.paid > 0 AND school_bills.due_on + COALESCE((
                SELECT late_grace_days FROM school_policy_versions v WHERE v.school_id = school_bills.school_id AND v.effective_on <= :today
                ORDER BY v.effective_on DESC, v.version DESC LIMIT 1), 0) < :today) IS TRUE AS overdue) AS due
    CROSS JOIN LATERAL (
      SELECT CASE WHEN sums.net <= 0 AND school_bills.total > 0 THEN 'Credited'
                  WHEN due.balance <= 0 THEN 'Paid'
                  WHEN pay.paid > 0 THEN 'Part Paid'
                  WHEN due.overdue THEN 'Overdue'
                  ELSE 'Due' END AS status) AS state
  SQL

  SCHOOL_NAME = "(SELECT sc.name FROM schools sc WHERE sc.id = school_bills.school_id)".freeze

  def initialize(school = nil, schools: nil, year: nil, period_index: nil, status: nil, q: nil, today: Date.current)
    @school = school
    @schools = schools ? Array(schools) : [ school ]
    @company = !schools.nil?
    @year = year
    @period = period_index.presence&.to_i
    @status = status.presence
    @q = q.to_s.strip.presence
    @today = today
  end

  # The bills shown (a relation, to page or export); work them out with #calc.
  def rows = searched(by_status(in_period)).includes(*loads).order(issued_on: :desc, id: :desc)

  # The overdue bills of the period, whatever the status and search.
  def overdue = calc(in_period.where("due.overdue").includes(*loads).to_a)

  def calc(bills)
    policies = SchoolBills::Calc.policies(@schools.map(&:id), today: @today)
    bills.map { SchoolBills::Calc.call(it, policy: policies[it.school_id], today: @today) }
  end

  def counts = TABS.counts(in_period)

  # The ids of the bills shown that still owe money (Tick All across pages).
  def owing_ids = searched(by_status(in_period)).where("due.balance > 0").pluck("school_bills.id")

  def kpis
    bills, billed, collected, unpaid, not_paid, overdue_balance, overdue_bills, credited = in_period.pick(
      *[ "COUNT(*)", "COALESCE(SUM(school_bills.total + notes.debit), 0)", "COALESCE(SUM(pay.paid), 0)",
         "COALESCE(SUM(GREATEST(due.balance, 0)), 0)", "COUNT(*) FILTER (WHERE due.balance > 0)",
         "COALESCE(SUM(due.balance) FILTER (WHERE due.overdue), 0)", "COUNT(*) FILTER (WHERE due.overdue)",
         "COALESCE(SUM(waived.other + waived.late + notes.credit), 0)" ].map { Arel.sql(it) }
    )
    late = overdue_bills.zero? ? 0.to_d : overdue.sum(0.to_d, &:late)
    { billed: billed.to_d.round(2), bills:, collected: collected.to_d.round(2), outstanding: (unpaid + late).to_d.round(2), not_paid:,
      overdue: (overdue_balance + late).to_d.round(2), overdue_bills:, credited: credited.to_d.round(2) }
  end

  private

  def loads = %i[school family lines payments waivers notes]

  def in_period
    scope = SchoolBill.issued.where(school: @schools)
    scope = scope.where(academic_year: @year, kind: "period", period_index: @period) if @year && @period
    scope.joins(SchoolBill.sanitize_sql([ MONEY, { today: @today } ]))
  end

  def by_status(scope)
    return scope unless @status
    return scope.where("due.overdue") if @status == "Overdue"

    scope.where("state.status = ?", @status)
  end

  # "Bill to" as SchoolBill#to_name: the typed name, else the family's, else the school's.
  def searched(scope)
    return scope unless @q

    scope.where(<<~SQL.squish, q: "%#{SchoolBill.sanitize_sql_like(@q)}%", company: @company)
      school_bills.number ILIKE :q OR school_bills.bill_to_code ILIKE :q
      OR COALESCE(NULLIF(school_bills.bill_to, ''), (SELECT f.name FROM families f WHERE f.id = school_bills.family_id), #{SCHOOL_NAME}) ILIKE :q
      OR (:company AND #{SCHOOL_NAME} ILIKE :q)
      OR EXISTS (SELECT 1 FROM school_bill_lines l WHERE l.school_bill_id = school_bills.id AND l.description ILIKE :q)
    SQL
  end
end
