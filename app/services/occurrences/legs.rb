# A run's legs before its first stop and after its last one (V8-R1, prototype `preLegs` / `prePhase` / `doPhase`): the
# trip's TripLeg rows as this run needs them, each with what the driver recorded (OccurrenceLegEvent).
# - standby: Occurrences::Standby decides (none on a shuttle run not ticked; report time = first pick-up − minutes; at the
#   first pick-up point = no drive of its own).
# - bus attendant pick-up (before) / drop-off (after): School Runs (V8-D3); never on a dry run; no drop-off when the
#   attendant did not board (leg_board false).
# `drive` = a drive of its own the driver walks (Arrive, Leave / Skip): `at: else`, and never on a disposal. Legs before
# the stops are walked in the trip's order (`position`; on a tie the attendant first, as the prototype's default).
# Convoy OS and the Driver app only: clients, parents and riders never see these places.
module Occurrences
  module Legs
    Leg = Data.define(:kind, :record, :side, :drive, :time_minute, :estimated, :event, :standby) do
      def before? = side == "before"
      def done? = !!event&.done?
      def time = Clock.hm(time_minute)
    end
    WORDS = { "standby" => "the standby area", "attendant_pickup" => "the bus attendant's pick-up",
              "attendant_dropoff" => "the bus attendant's drop-off" }.freeze

    module_function

    # → { before: [Leg], after: [Leg] }. points: the run's planned points when already loaded.
    def for(occ, points: nil)
      trip = occ.trip
      return { before: [], after: [] } if trip.nil? || occ.school_route_id

      legs = trip.legs.filter_map { leg(occ, it, points) }
      pickup = legs.find { it.kind == "attendant_pickup" }
      legs.reject! { it.kind == "attendant_dropoff" } if pickup&.event&.boarded == false
      before, after = legs.partition(&:before?)
      { before: before.sort_by { [ it.record.position, it.kind == "standby" ? 1 : 0 ] }, after: }
    end

    # The first leg before the stops the driver still has to drive (arrive, then leave or skip), or nil: Point 1 can't be
    # arrived at while there is one.
    def open_before(occ, legs = self.for(occ)) = legs[:before].find { it.drive && !it.done? }

    def word(kind) = WORDS.fetch(kind.to_s)

    def leg(occ, record, points)
      event = occ.leg_event(record.kind)
      drive = record.at == "else" && occ.kind != "disposal"
      if record.is_a?(TripStandby)
        info = Standby.for(occ, points:) or return nil
        return Leg.new(kind: "standby", record:, side: "before", drive: drive && info.separate?, time_minute: info.report_minute,
                       estimated: false, event:, standby: info)
      end
      return nil if occ.trip.dry_run?

      Leg.new(kind: record.kind, record:, side: record.side, drive:, time_minute: record.time || record.time_estimated,
              estimated: record.time.nil? && !record.time_estimated.nil?, event:, standby: nil)
    end
  end
end
