# Write a confirmed request into the school's route plans from its date, once (Convoy OS planSync / pcOf): a new child
# once paid (join), a new address once confirmed or agreed (move), a session added or dropped, a leaver from the day
# after the last day, a change of address that stopped the service (leave). What each session asks comes from
# BusRequests::Sessions; the bus is the one the office picked, else the one holding the seat, else the best that day.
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

      any = false
      lines = list.map do |c|
        r = Plans::ApplyChange.call(@req.school, c, request: @req)
        any ||= r[:ok]
        r[:ok] && r[:impact].present? ? "#{r[:txt]}. #{r[:impact].join('. ')}" : r[:txt]
      end
      @req.update!(planned_at: Time.current, planned_ok: any, plan_lines: lines)
      tell = any ? ". The parents whose times change, and the driver and attendant the day before, are to be told" : ""
      @req.log!("Route plan: #{lines.join(' | ')}#{tell}", by: @user || "Convoy")
      lines
    end

    def changes
      return [] if @req.school_rider.nil? || @req.planned_at || !confirmed?

      rows = @req.sessions.index_by(&:session)
      held = @req.places.index_by(&:session)
      asks.filter_map do |a|
        next unless a.on

        row = rows[a.session]
        { session: a.session, from: a.on, op: a.operation == "leave" && @req.kind == "svc" ? "drop" : a.operation, rid: a.rid, home: a.home,
          stop_name: row&.picked_stop_name || a.stop_name, route_id: row&.picked_route_id || held[a.session]&.school_route_id, place: row&.picked_place }
      end
    end

    private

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
