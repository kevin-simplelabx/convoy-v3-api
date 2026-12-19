# Where driver time offs show on the Scheduler between two dates (V5-B1), in a few queries for many records.
# A block = one time off on one date on one bus the driver drives that day:
#   - own buses from the default driver schedule: the entry in force when the day starts, plus any entry starting later
#     that day (a driver switching buses at 06:30 has the block on both);
#   - every replacement naming the driver as the new driver (Driver Unavailable / Driver Away: the original bus; Vehicle
#     Down, Crew Swap, Handover: the new bus).
# A driver with no bus that day has no block (the record is still listed). Overlaps = any run on that bus, date and time,
# whoever drives it (School Bus route runs too), except cancelled ones; kept = the office marked Keep for that run.
class DriverTimeOffBlocks
  Run = Data.define(:id, :date, :vehicle_id, :start_time, :end_time, :key, :title)

  # runs: the window's runs when already loaded (the Scheduler), else they are read here.
  def initialize(time_offs, from:, to:, runs: nil)
    @time_offs = time_offs.to_a
    @from = from
    @to = to
    @given_runs = runs
  end

  # { time_off_id => { blocks: [{ date, vehicle_id, start_time, end_time, to_decide }], overlaps: [...], to_decide } }
  def by_time_off
    @by_time_off ||= @time_offs.to_h { |o| [ o.id, result_for(o) ] }
  end

  # The run's first time off not kept: { [occurrence_id, date] => DriverTimeOff } (the run tooltip line).
  def unkept_by_run
    @unkept_by_run ||= @time_offs.each_with_object({}) do |o, out|
      by_time_off[o.id][:overlaps].each { |h| out[[ h[:occurrence_id], h[:date] ]] ||= o unless h[:kept] }
    end
  end

  # Is this run in one of the time off's blocks?
  def overlaps?(time_off, occurrence_id, date)
    by_time_off.dig(time_off.id, :overlaps).to_a.any? { it[:occurrence_id] == occurrence_id && it[:date] == date }
  end

  private

  def result_for(time_off)
    s, e = time_off.span
    from_hm, to_hm = time_off.span_hm
    blocks = []
    overlaps = []
    dates(time_off).each do |date|
      buses_of(time_off, date).each do |vehicle_id|
        hits = (runs_by_bus_date[[ vehicle_id, date ]] || []).select { |r| r.start_time < e && r.end_time > s }
        rows = hits.map do |r|
          { occurrence_id: r.id, date:, vehicle_id:, key: r.key, title: r.title, start_time: Clock.hm(r.start_time), end_time: Clock.hm(r.end_time),
            kept: kept.include?([ time_off.id, r.id, date ]) }
        end
        overlaps.concat(rows)
        blocks << { date:, vehicle_id:, start_time: from_hm, end_time: to_hm, to_decide: rows.count { !it[:kept] } }
      end
    end
    { blocks:, overlaps:, to_decide: overlaps.count { !it[:kept] } }
  end

  def dates(time_off) = ([ time_off.starts_on, @from ].max..[ time_off.ends_on, @to ].min)

  def buses_of(time_off, date)
    return [] unless (driver_id = time_off.driver_id)

    own = schedules.filter_map do |vehicle_id, list|
      in_day = list.select { it.starts_on <= date }
      day_start = in_day.select { it.started_by?(date, 0) }.last
      vehicle_id if [ day_start, *in_day.select { it.starts_on == date && it.start_time.positive? } ].compact.any? { it.driver_id == driver_id }
    end
    covers = replacements.select { it.driver_id == driver_id && (it.starts_on..it.ends_on).cover?(date) }
                         .map { it.kind_drv? ? it.original_vehicle_id : (it.vehicle_id || it.original_vehicle_id) }
    (own + covers).uniq
  end

  def driver_ids = @driver_ids ||= @time_offs.filter_map(&:driver_id).uniq

  # Every schedule entry of the kept own buses the drivers ever had (the entry before the window decides its first day).
  def schedules
    @schedules ||= VehicleDriverSchedule.joins(:vehicle).merge(Vehicle.kept)
                                        .where(vehicle_id: VehicleDriverSchedule.where(driver_id: driver_ids).select(:vehicle_id), starts_on: ..@to)
                                        .order(:starts_on, :start_time).group_by(&:vehicle_id)
  end

  def replacements
    @replacements ||= Replacement.where(driver_id: driver_ids).overlapping(@from, @to).to_a
  end

  def bus_ids
    @bus_ids ||= (schedules.keys + replacements.flat_map { [ it.original_vehicle_id, it.vehicle_id ] }).compact.uniq
  end

  def runs_by_bus_date
    @runs_by_bus_date ||= begin
      list = if @given_runs
        @given_runs.reject(&:cancelled?).select { bus_ids.include?(it.vehicle_id) }
      else
        TripOccurrence.visible.where.not(status: "cancelled").where(vehicle_id: bus_ids, date: @from..@to)
                      .includes(:trip, school_route: { plan: :school }).to_a
      end
      list.map { |o| d = o.decorate; Run.new(o.id, o.date, o.vehicle_id, o.start_time, o.end_time, d.key, d.title) }.group_by { [ it.vehicle_id, it.date ] }
    end
  end

  def kept
    @kept ||= DriverTimeOffKeep.where(driver_time_off_id: @time_offs.map(&:id), occurrence_date: @from..@to)
                               .pluck(:driver_time_off_id, :occurrence_id, :occurrence_date).to_set
  end
end
