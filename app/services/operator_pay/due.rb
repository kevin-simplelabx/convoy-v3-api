# Operator Payments > Payment Requests: everything owed to operators and not in a batch yet.
#   run:<id>:<date>     a run on an operator's bus (3 months back to the end of this month) at its operator cost
#                       (the pay agreed on the assignment, split per run; else the trip's operator cost; else the
#                       external operator's cost per trip), or the cost Finance set. Cancelled runs only when the trip
#                       pays operators in full for cancellations. Ready once the run is done and has a cost.
#   replacement:<id>    a replacement we arranged for an operator's bus: its deduction + premium taken off.
#   commission:<id>:<date>  V7-G1: our commission to a transport-company client for a run of its trip billed to the End
#                       Customer (Trips::Commission, GST included), paid to the Managed Operator linked to that client
#                       (clients.operator_id); not linked yet = held under Unlinked. None for cancelled runs and handover
#                       halves (part 2). Ready once the run is done (every past run counts, Missed too, Q3).
#   item:<id>           a manual item (pay or deduct).
#   school_payout:<id>  a school's pay run for an operator's month (School Finance): what is left to pay; ready once approved.
module OperatorPay
  class Due < ApplicationService
    Item = Struct.new(:ref, :source, :operator, :description, :details, :item_on, :amount, :ready, :why, :editable, :item_id, keyword_init: true)

    # V7-G1: the payee of a transport company's commission while no Managed Operator is linked to it (one group per client).
    Unlinked = Data.define(:client) do
      def id = nil
      def name = client.name
      def name_unknown? = false
      def decorate = self
      def why = "Link #{client.name} to its Managed Operator (Managed Clients > Edit) to pay the commission"
      def pays_by = { method: "Not set", to: "Add payment details in Managed Operators", warn: true }
    end

    def initialize(operator_id: nil, now: Time.current)
      @operator_id = operator_id
      @now = now
      @today = now.to_date
    end

    def call
      taken = OperatorPayBatchLine.joins(operator_pay_batch_operator: :operator_pay_batch)
                                  .where(operator_pay_batches: { company_id: ActsAsTenant.current_tenant.id }).pluck(:ref).to_set
      (runs + commissions + replacements + items + school_runs).reject { |i| taken.include?(i.ref) }.each { |i| hold_unnamed(i) }
    end

    private

    # Nothing goes into a batch for a company with no name yet.
    def hold_unnamed(item)
      return unless item.operator.name_unknown?

      item.ready = false
      item.why = Operator::NAME_FIRST
    end

    def runs
      scope = TripOccurrence.visible.without_dry_runs.where.not(operator_id: nil).between(@today.beginning_of_month << 3, @today.end_of_month)
                            .includes(:operator, :trip).chronological
      scope = scope.where(operator_id: @operator_id) if @operator_id
      list = scope.to_a
      overrides = OperatorCostOverride.where(occurrence_id: list.map(&:id)).to_h { |o| [ [ o.occurrence_id, o.occurrence_date ], o.amount ] }
      list.filter_map do |o|
        next if o.cancelled? && !o.trip&.operator_paid_full?

        cost = overrides[[ o.id, o.date ]] || o.operator_cost || o.operator&.cost_per_trip
        why = ("Set the cost" if cost.nil?) || ("Not run yet" unless o.billable_done?(@now))
        Item.new(ref: "run:#{o.id}:#{o.date}", source: "trip", operator: o.operator, description: o.trip&.title || o.trip_label,
                 details: [ o.trip_label, Company.time_text(o.start_time), (o.cancelled? ? "cancelled, paid in full" : nil) ].compact.join(" | "),
                 item_on: o.date, amount: cost&.to_d, ready: why.nil?, why:, editable: true)
      end
    end

    def commissions
      scope = TripOccurrence.visible.without_dry_runs.where(part: 1).where.not(status: "cancelled")
                            .where(trip_id: Trip.where.not(commission_kind: nil).select(:id))
                            .between(@today.beginning_of_month << 3, @today.end_of_month)
                            .includes(:trip_run, trip_revision: %i[price_cells vehicle_slots runs], trip: [ { parties: :client }, { client: :operator } ]).chronological
      scope = scope.where(trip_id: Trip.joins(:client).where(clients: { operator_id: @operator_id }).select(:id)) if @operator_id
      gst = Cancellations::Gst.current
      commission = {}
      scope.filter_map do |o|
        trip = o.trip
        rule = commission[o.trip_revision_id] ||= Trips::Commission.new(trip, gst:) # the agreed amount of the run's revision
        amount = rule.amount(o)
        next unless amount.positive?

        payee = trip.client.operator&.then { it.kept? && !it.name_unknown? ? it : nil } || Unlinked.new(trip.client)
        why = (payee.why if payee.is_a?(Unlinked)) || ("Not run yet" unless o.billable_done?(@now))
        bus = " (bus #{o.slot_no} of #{trip.vehicles_count})" if trip.vehicles_count > 1
        Item.new(ref: "commission:#{o.id}:#{o.date}", source: "commission", operator: payee, description: "Commission | #{trip.title}#{bus}",
                 details: [ o.trip_label, Company.time_text(o.start_time), "Billed to #{trip.client_end_customer.name}", rule.basis_text(o),
                            "GST included" ].join(" | "),
                 item_on: o.date, amount:, ready: why.nil?, why:, editable: false)
      end
    end

    def replacements
      scope = Replacement.arranged_by_us.where("COALESCE(deduction, 0) + COALESCE(premium, 0) > 0").includes(original_vehicle: :operator)
      scope.filter_map do |r|
        op = r.original_vehicle&.operator
        next unless op && (@operator_id.nil? || op.id == @operator_id)

        Item.new(ref: "replacement:#{r.id}", source: "replacement", operator: op, description: "Replacement bus we arranged",
                 details: "#{r.original_vehicle.plate} | #{Company.date_text(r.starts_on)} to #{Company.date_text(r.ends_on)}",
                 item_on: r.starts_on, amount: -(r.deduction.to_d + r.premium.to_d), ready: true, editable: false)
      end
    end

    def school_runs
      scope = SchoolPayout.includes(:school, :operator, :adjustments, :payments)
      scope = scope.where(operator_id: @operator_id) if @operator_id
      scope.filter_map do |p|
        left = p.base && (SchoolPay.net(p.base, p.auto_lines.map(&:symbolize_keys), p.adjustments.to_a) - p.paid_amount).round(2)
        next if left && left <= 0.005

        paid = p.paid_amount
        why = { "draft" => "Not sent to Finance", "ready" => "Waiting for approval" }[p.status]
        Item.new(ref: SchoolPay.ref(p), source: "school", operator: p.operator, description: "#{p.school.name} | School routes",
                 details: [ p.month.strftime("%b %Y"), ("#{p.routes_count} route#{'s' unless p.routes_count == 1}" if p.routes_count),
                            ("S$#{format('%.2f', paid)} paid before" if paid.positive?) ].compact.join(" | "),
                 item_on: p.month.end_of_month, amount: left, ready: why.nil?, why:, editable: false)
      end
    end

    def items
      scope = OperatorPayItem.includes(:operator)
      scope = scope.where(operator_id: @operator_id) if @operator_id
      scope.map do |i|
        Item.new(ref: "item:#{i.id}", source: "item", operator: i.operator, description: i.description, item_on: i.item_on,
                 amount: i.amount, ready: true, editable: false, item_id: i.id)
      end
    end
  end
end
