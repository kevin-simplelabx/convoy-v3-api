# Apply Draft (logic/mixins/plan.js pnApply): writes the draft's changes into Live from its date, in one transaction under the
# per-trip / per-route advisory locks.
#   - nothing to apply (no move, no driver change) = 422 no_changes; a placement with clashes or trips left on Unassigned =
#     422 confirm (details = the warnings) unless force: true;
#   - moves the user may approve (FleetPlan.approver_kinds) are written by FleetPlan::Write (assignments, route bus changes,
#     notices); the others become pending requests (the item stays on its bus); a pending request of another draft for the
#     same item is closed (declined, "Replaced by …");
#   - default driver changes are written whoever applies (no approval in the prototype);
#   - a version of Live after the writes is saved, the draft is marked applied.
# Notices (V4-E1, source plan) are sent after the commit when the rule / choice says so.
#   notice      send_now | send_later (default) | keep_pending | dont_send — notices 1 hour – 7 days ahead
#   send_at     Send Later's full hour (default: the next one)
#   notice_soon send_now (default) | dont_send — notices under 1 hour ahead
#   notify_now  the opt rule (over 7 days)
#   pay         { item_key => amount } per run, for a move to an operator bus
module FleetPlan
  class Apply < ApplicationService
    Result = Data.define(:draft, :written, :requests, :drivers, :notices, :version)

    def initialize(draft:, user:, notice: nil, send_at: nil, notice_soon: nil, notify_now: false, pay: {}, force: false, lock_version: nil, now: Time.current)
      @draft = draft
      @user = user
      @notice = notice.presence
      @send_at = send_at
      @notice_soon = notice_soon.presence
      @notify_now = notify_now
      @pay = pay.to_h.transform_keys(&:to_s)
      @force = ActiveModel::Type::Boolean.new.cast(force) || false
      @lock_version = lock_version
      @now = now
    end

    def call
      raise Error.new("This draft is already applied. Make a new draft to change more", code: "applied") if @draft.applied?
      raise Error.new("Its Takes Effect On date has passed. Edit the draft to pick a new date", code: "date_passed", field: :effective_from) if @draft.effective_from < @now.to_date
      send_at = check_notice!
      writer = Write.new(draft: @draft, user: @user, effective_from: @draft.effective_from, notice: @notice, send_at:,
                         notice_soon: @notice_soon, notify_now: @notify_now, now: @now)
      result = FleetPlanDraft.transaction do
        Drafts.lock!(@draft, @lock_version)
        items = Drafts.live(@draft)
        state = DraftState.new(@draft, items)
        changes = state.changes
        drivers = state.driver_changes(Home.default_drivers(Vehicle.kept.own.to_a, @draft.effective_from).transform_values(&:id))
        raise Error.new("This draft has no changes from Live. Move a trip or change a driver first", code: "no_changes") if changes.empty? && drivers.empty?

        confirm!(state, items)
        kinds = FleetPlan.approver_kinds(@user)
        now, wait = changes.partition { kinds.include?(FleetPlan.approval_kind(it.item)) }
        moves = now.map { Write::Move.new(item: it.item, from: it.from, to: it.to, pay: pay_for(it)) }
        Occurrences::Sync.lock!(trips: now.filter_map { it.item.trip }, routes: now.filter_map { it.item.route })
        close_superseded(changes.map(&:key))
        writer.moves(moves)
        writer.drivers(drivers)
        requests = wait.map { request(it) }
        version = SaveVersion.call(name: "Applied: #{@draft.name}", date: @draft.effective_from, user: @user, auto: true, draft: @draft, now: @now)
        @draft.update!(status: "applied", applied_by: @user, applied_at: @now)
        Result.new(draft: @draft, written: now.size, requests:, drivers: drivers.size, notices: nil, version:)
      end
      result.with(notices: writer.deliver!)
    end

    private

    # Returns Send Later's hour, if one was picked.
    def check_notice!
      raise Error.new(BusChangeNotices::CHOICES_TEXT, field: :notice) if @notice && !BusChangeNotices::CHOICES.include?(@notice.to_s)
      raise Error.new("Choose Send Now or Don't Send", field: :notice_soon) if @notice_soon && !BusChangeNotices::SOON_CHOICES.include?(@notice_soon.to_s)

      send_at = BusChangeNotices.parse_send_at(@send_at)
      BusChangeNotices.check_send_at!(send_at, now: @now) if send_at
      send_at
    end

    # Clashes and Unassigned on the draft's placement: the FE shows them and sends force: true to go ahead.
    def confirm!(state, items)
      return if @force

      placed = items.reject(&:one_off).map { |item| item.dup.tap { it.vehicle_id = state.vehicle_for(item.key) } }
      clashes = placed.select(&:vehicle_id).group_by(&:vehicle_id).sum do |_, list|
        list.sort_by(&:start).combination(2).count { |a, b| a.finish > b.start }
      end
      unassigned = placed.count { it.vehicle_id.nil? }
      return if clashes.zero? && unassigned.zero?

      words = [ (clashes.positive? ? "#{clashes} #{'clash'.pluralize(clashes)} (a bus on two trips at once)" : nil),
                (unassigned.positive? ? "#{unassigned} #{'trip'.pluralize(unassigned)} on Unassigned" : nil) ].compact
      raise Error.new("#{words.join('. ')}. Apply anyway?", code: "confirm", details: { clashes:, unassigned: })
    end

    def pay_for(change)
      value = @pay[change.key]
      return nil if value.blank?

      amount = BigDecimal(value.to_s, exception: false)
      if amount.nil? || amount.negative?
        raise Error.new("Enter the operator pay per run for #{change.item.title} as an amount, 0 or more", field: :pay)
      end

      amount.round(2)
    end

    def request(change)
      item = change.item
      FleetPlanRequest.create!(
        draft: @draft, item_key: item.key, trip: item.trip, school_route: item.route, title: item.title, kind: FleetPlan.approval_kind(item),
        from_vehicle_id: change.from, to_vehicle_id: change.to, effective_from: @draft.effective_from,
        pay_amount: (pay = pay_for(change)), pay_basis: pay && "run", created_by: @user
      )
    end

    # A later draft decides for the same item: an earlier pending request about it is closed.
    def close_superseded(keys)
      FleetPlanRequest.pending.where(item_key: keys).where.not(fleet_plan_draft_id: @draft.id).lock.find_each do |r|
        r.update!(status: "declined", decided_at: @now, note: "Replaced by draft #{@draft.name}")
      end
    end
  end
end
