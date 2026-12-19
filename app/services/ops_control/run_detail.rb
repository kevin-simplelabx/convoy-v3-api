# Ops Overview trip details drawer and Locate (V5-D3): the board row of one run (trip status, device, alerts, driver with
# phone and shift) plus the vehicle, progress, the stops in the Driver app's order (planned, done, current / next with about
# when, students per stop on school trips: counts only), the students on board and the bus's last position.
module OpsControl
  class RunDetail < ApplicationService
    def initialize(occ, now: Time.current)
      @occ = occ
      @now = now
    end

    def call
      sessions = Sessions.new([ @occ ], @now)
      check = Check.new(@occ, now: @now, session: sessions.current(@occ), last_seen: sessions.last_seen(@occ))
      status = check.status
      done = status.points_done
      total = status.points_total
      bus = @occ.vehicle
      Board.new([ check ], now: @now).row(check).merge(
        vehicle: bus && { id: bus.id, plate: bus.plate, make: bus.make, model: bus.model },
        progress: { points_done: done, points_total: total, percent: total.zero? ? 0 : (done * 100.0 / total).round },
        stops: status.stops, students: status.students, position: status.position
      )
    end
  end
end
