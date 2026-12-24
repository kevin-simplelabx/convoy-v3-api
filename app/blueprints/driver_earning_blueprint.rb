# Convoy Driver app › My Earnings (DriverApp::Earnings::Out): the month card (total, status, parts), runs by day and,
# for an earlier month, the statement (the same data as HR > Earnings > Export Statement; the app prints it).
# Issue reasons are the office's notes and are not sent: a held run is only "on_hold".
class DriverEarningBlueprint < Blueprinter::Base
  RUN_STATUSES = { "completed" => "completed", "issue" => "on_hold", "after" => "after", "missed" => "missed", "cancelled" => "cancelled", "running" => "running",
                   "not_started" => "not_started" }.freeze

  field :state
  field :scope
  field(:months) { |o| o.months.map { |m| { month: m[:month].strftime("%Y-%m"), confirmed: m[:confirmed] } } }
  field(:month) { |o| o.month&.strftime("%Y-%m") }
  field(:current) { |o| o.month && o.current? }
  # in_progress (this month) | to_confirm (ended, waiting for the company) | confirmed
  field(:status) do |o|
    if o.pay.nil? then nil
    elsif o.pay.confirmed then "confirmed"
    elsif o.current? then "in_progress"
    else "to_confirm"
    end
  end
  field(:company_name) { |o| o.company&.name }
  field(:confirmed) { |o| (c = o.pay&.confirmed) && { by: c.confirmed_by&.shown_name, at: c.confirmed_at } }
  field(:total) { |o| o.pay && (o.pay.confirmed ? o.pay.confirmed.total : o.pay.total).round(2) }
  field(:parts) { |o| o.pay && parts(o.pay) }
  # The pay rules have no deductions yet; the app hides the line at 0.
  field(:deductions) { |o| o.pay && 0.to_d }
  field(:held) { |o| o.pay&.runs&.count { |r| r.status == "issue" } }
  field(:days) { |o| o.pay && days(o.pay) }
  field(:statement) { |o| statement(o) if o.pay && !o.current? }

  # Lines of a confirmed month, or the live rows plus the bonuses paid this month, read as the app's parts.
  def self.parts(pay)
    if pay.confirmed
      lines = pay.confirmed.lines.map { |l| { key: l.key, label: l.label, amount: l.amount, paid_units: l.paid_units, unit_rate: l.unit_rate } }
      Pay::Parts.call(lines, trips: pay.confirmed.runs.count { |r| r.hours.nil? })
    else
      lines = pay.result.parts.flat_map(&:rows).map { |r| r.merge(paid_units: Pay::Parts.units(r), unit_rate: Pay::Parts.rate(r)) }
      lines += pay.bonuses.select { |b| b[:paid_now] }.map { |b| { key: "bonus", label: "Bonus: #{b[:name]}", amount: b[:amount] + b[:adjust].to_d } }
      Pay::Parts.call(lines, trips: pay.runs.count { |r| r.status == "completed" && r.hours.nil? })
    end
  end

  # Runs up to today (not upcoming ones), newest day first.
  def self.days(pay)
    frozen = pay.confirmed&.runs&.index_by(&:occurrence_id) || {}
    runs = pay.runs.select { |r| RUN_STATUSES.key?(r.status) && r.occurrence.date <= Date.current }
    runs.group_by { |r| r.occurrence.date }.sort_by { |date, _| date }.reverse.map do |date, list|
      rows = list.map do |r|
        occ = r.occurrence
        { id: occ.id, start_time: Clock.hm(occ.start_time), end_time: Clock.hm(occ.end_time), trip_label: occ.trip_label,
          title: occ.school_route ? occ.school_route.title : occ.trip&.title, kind: occ.kind,
          trip_value: r.hours ? nil : occ.trip_value, hours: r.hours, status: RUN_STATUSES[r.status],
          amount: r.status == "completed" ? (frozen[occ.id]&.amount || pay.result.job_pay[occ.id] || 0.to_d) : nil }
      end
      { date:, total: rows.sum(0.to_d) { |x| x[:amount].to_d }, runs: rows }
    end
  end

  # HR > Earnings > Export Statement: header, Pay Breakdown, total, Trips. confirmed nil = "Provisional, not yet confirmed".
  def self.statement(o)
    pay = o.pay
    breakdown = PayEarningBlueprint.breakdown(pay)
    unless pay.confirmed
      bonuses = pay.bonuses.select { |b| b[:paid_now] }
      breakdown += [ { from: nil, to: nil, scheme: nil, rows: bonuses.map { |b| { label: "Bonus: #{b[:name]}", amount: b[:amount] + b[:adjust].to_d, text: b[:sub], key: "bonus" }.compact } } ] if bonuses.any?
    end
    { company: o.company.name, driver: pay.driver.name, plate: o.vehicle&.plate,
      schemes: pay.result.parts.filter_map { |p| p.scheme && { from: p.from, to: p.to, name: p.scheme.name, rate_plan: p.scheme.rate_plan&.name } },
      month: pay.month.strftime("%Y-%m"), confirmed: pay.confirmed && { by: pay.confirmed.confirmed_by&.shown_name, at: pay.confirmed.confirmed_at },
      total: (pay.confirmed ? pay.confirmed.total : pay.total).round(2), breakdown:,
      runs: PayEarningBlueprint.runs(pay).map { |r| r.except(:issue, :plate, :trip_id).merge(status: RUN_STATUSES.fetch(r[:status], r[:status])) },
      printed_on: Date.current }
  end
end
