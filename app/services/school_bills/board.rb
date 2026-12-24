# The Family Bills card of Collections (port of fiColVals) for one billing period of a year: who pays (parents get one
# bill per family; a school paying per rider or per bus gets one bill, to its Managed Client), the periods to pick, the
# last draft (when, by whom, what it left out) or when Convoy will draft, and the period's bills, drafts first, paged in
# SQL (page, limit; `paging` = { page, limit, count, pages } for the response's meta).
module SchoolBills
  class Board < ApplicationService
    NAME = "COALESCE(NULLIF(school_bills.bill_to, ''), (SELECT f.name FROM families f WHERE f.id = school_bills.family_id), (SELECT sc.name FROM schools sc WHERE sc.id = school_bills.school_id))".freeze

    def initialize(year, index: nil, q: nil, page: nil, limit: nil, today: Date.current)
      @year = year
      @page = [ page.to_i, 1 ].max
      @limit = limit.to_i.clamp(1, 500) if limit.present?
      @limit ||= 50
      @school = year.school
      @index = index
      @q = q.to_s.strip.downcase.presence
      @today = today
    end

    def call
      table = @year.fare_table
      return { on: false, error: "Lock the Bus Fares for this year first" } unless table&.locked?

      periods = FareTables.periods(@year, table)
      months = FareTables.bill_months(@year, table)
      i = @index.presence&.to_i&.clamp(0, periods.size - 1) || SchoolBills.current_index(@year, @today)
      start = table.cycle == "month" ? months[i] : (periods[i][:starts_on] || months[i])
      settings = FinanceSetting.current
      due = SchoolBills.due_on(@school.policy_versions.in_use_on(@today), start)
      run = SchoolBillRun.includes(:drafted_by).find_by(school: @school, academic_year: @year, period_index: i)
      bills = SchoolBill.where(school: @school, academic_year: @year, kind: "period", period_index: i)
      total, drafts, issued, amount = bills.pick(Arel.sql("COUNT(*)"), Arel.sql("COUNT(*) FILTER (WHERE status = 'draft')"),
                                                 Arel.sql("COUNT(*) FILTER (WHERE status = 'issued')"), Arel.sql("COALESCE(SUM(total), 0)"))
      pager = Pagy.new(count: searched(bills).count, page: @page, limit: @limit)
      shown = searched(bills).includes(:family, :lines).order(Arel.sql("(school_bills.status = 'issued')"), Arel.sql(NAME), :id).offset(pager.offset).limit(pager.limit)
      payer = { "parents" => "family", "school" => "school", "bus" => "bus" }[table.payer]
      client = @school.client
      { on: true, payer:, academic_year_id: @year.id, period_index: i,
        periods: periods.each_index.map { |j| { index: j, label: period_label(table, periods, months, j), month: months[j] } },
        due_on: due, draft_on: due - settings.school_bill_draft_days,
        bill_to: payer == "family" ? nil : { managed_client: client && { id: client.id, name: client.name }, linked: client.present? },
        run: run && { drafted_at: run.drafted_at, by: run.drafted_by&.name || "Convoy", auto: run.auto, label: run.label, due_on: run.due_on,
                      skipped: run.skipped, unlinked: run.unlinked },
        counts: { bills: total, drafts:, issued:, amount: amount.to_d.round(2) },
        can_issue: drafts.positive? && (payer == "family" || client.present?),
        settings: { draft_days: settings.school_bill_draft_days, start_rule: settings.school_bill_start_rule },
        rows: shown.map { row(it) }, paging: { page: pager.page, limit: pager.limit, count: pager.count, pages: pager.pages } }
    end

    private

    # A draft's name, code or a child on its lines.
    def searched(scope)
      return scope unless @q

      scope.where(<<~SQL.squish, q: "%#{SchoolBill.sanitize_sql_like(@q)}%")
        #{NAME} ILIKE :q OR school_bills.bill_to_code ILIKE :q
        OR EXISTS (SELECT 1 FROM school_bill_lines l WHERE l.school_bill_id = school_bills.id AND l.child_name ILIKE :q)
      SQL
    end

    def period_label(table, periods, months, j)
      m = "#{FareTables::MONTHS[months[j].month - 1]} #{months[j].year}"
      table.cycle == "month" ? m : "#{periods[j][:label]} | billed #{m}"
    end

    def row(b)
      kids = b.lines.reject(&:credit_note_id).filter_map(&:child_name).uniq
      { id: b.id, status: b.status, number: b.number, family_id: b.family_id, bill_to: b.to_name, bill_to_code: b.bill_to_code, children: kids,
        amount: b.draft? ? b.lines.sum(0.to_d, &:amount) : b.total, part_charges: b.lines.to_a.count { it.note.present? },
        lines: b.lines.map { it.slice(:rid, :child_name, :description, :note, :amount) } }
    end
  end
end
