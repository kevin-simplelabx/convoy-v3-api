# Write a confirmed request into the school's route plans from its date, once (Convoy OS planSync / pcOf): a new child
# once paid, or at once when the school pays (join), a new address once confirmed or agreed (move), a session added or dropped, a
# leaver from the day after the last day, a change of address that stopped the service (leave). What each session asks comes from
# BusRequests::Sessions; the bus and the place are the ones kept on the request (picked_*, BusRequests::Picks) while that bus can
# still take the child, else the best that day; afterwards picked_* is where the child was put.
# The routes, the request and the route changes (who is told when, RecordRoutes) are written in one transaction.
# The result lines stay on the request.
module BusRequests
  class PlanSync < ApplicationService
    def initialize(req, user: nil)
      @req = req
      @user = user
    end

    def call
      list = changes
      return if list.empty?

      ApplicationRecord.transaction do
        BusRequests.lock_school!(@req.school)
        done = list.map { |c| [ c, Plans::ApplyChange.call(@req.school, c, request: @req) ] }
        any = done.any? { |_, r| r[:ok] }
        lines = done.map { |_, r| r[:ok] && r[:impact].present? ? "#{r[:txt]}. #{r[:impact].join('. ')}" : r[:txt] }
        keep_buses(done.select { |_, r| r[:ok] && r[:bus] })
        @req.update!(planned_at: Time.current, planned_ok: any, plan_lines: lines)
        @req.log!("Route plan: #{lines.join(' | ')}", by: @user || "Convoy")
        ok = done.map(&:last).select { it[:ok] }
        # Asked on behalf of the person who confirmed it when the parent's answer or payment writes it.
        RecordRoutes.call(@req, ok.flat_map { it[:routes] }, later: ok.flat_map { it[:later] }, from: list.first[:from], user: @user || @req.offer&.offered_by || @req.confirmed_by)
        lines
      end
    end

    def changes
      return [] if @req.school_rider.nil? || @req.planned_at || !confirmed?

      rows = @req.sessions.reload.index_by(&:session)
      asks.filter_map do |a|
        next unless a.on

        row = rows[a.session]
        { session: a.session, from: a.on, op: a.operation == "leave" && @req.kind == "svc" ? "drop" : a.operation, rid: a.rid, home: a.home,
          stop_name: (row.picked_stop_name if row && !row.picked_joins_stop) || a.stop_name, route_id: row&.picked_route_id, place: row&.picked_place }
      end
    end

    private

    # Where the child is now: the route of the plan version just written.
    def keep_buses(done)
      rows = Picks.rows(@req, done.to_h { |c, _| [ c[:session], c[:op] == "drop" ? "leave" : c[:op] ] })
      done.each { |c, r| Picks.write(rows[c[:session]], r[:bus], stop_name: c[:stop_name]) }
    end

    def confirmed?
      st = @req.live_status
      case @req.kind
      when "new" then !@req.renew && st == "Active"
      when "adr" then st == "Stopped" || (st == "Active" && @req.lat.present?)
      when "svc" then st == "Active"
      when "stop" then %w[Stopping Stopped].include?(st)
      end
    end

    # A change of address that ended the service takes the child off every session.
    def asks
      list = Sessions.of(@req)
      return list unless @req.kind == "adr" && @req.live_status == "Stopped"

      Sessions.both(@req.school_rider).map { Sessions::Ask.new(session: it, operation: "leave", rid: @req.school_rider.rid, on: @req.effective_on, home: {}, stop_name: nil) }
    end
  end
end
