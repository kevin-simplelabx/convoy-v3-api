# Live Map: the company's drivers who are On Shift but have no vehicle now and no run on the road (V4-A4), with the place
# the Driver app last sent. One person has one shift state and one place for every company they work for, so a row is shown
# only when all of this holds, and every check is made in bulk (no query per driver):
#   - the record is the company's own, active (own driver or operator driver), and its person is on shift;
#   - the place was reported under THIS company (driver_locations.company_id = the membership picked on the phone), so a
#     driver working for two companies is seen only where they are working;
#   - no run of the person is on the road at any company (that is the bus's trace, and the place may be left from before);
#   - no vehicle now: no default-driver entry in force (own driver) / no vehicle on the record (operator driver);
#   - the place is at most WINDOW old; stale = older than STALE_AFTER.
# Only the company's own record of the person is read (name, phone); nothing from the person's profile.
class DriversWithoutVehicle
  WINDOW = 12.hours
  STALE_AFTER = 5.minutes
  # On shift (DriverApp::Shift): an open period, or nothing in the log (the app starts On).
  ON_SHIFT = "EXISTS (SELECT 1 FROM driver_shifts s WHERE s.driver_account_id = driver_accounts.id AND s.ended_at IS NULL) OR " \
             "NOT EXISTS (SELECT 1 FROM driver_shifts s WHERE s.driver_account_id = driver_accounts.id)".freeze

  def initialize(company, now: Time.current)
    @company = company
    @now = now
  end

  # [{ id, kind, name, phone, on_shift_since, device_model, lat, lng, recorded_at, stale, device_status, location_off, source,
  #    speed_kmh, heading, accuracy_m }] — device_status moving / parked / weak (V5-D2) / location_off / offline by the Driver app
  #    report, as a bus driven with the app (LiveMap::DeviceStatus.ring, V6-B2: offline = no position or status message for 10 min)
  def rows
    members = candidates
    return [] if members.empty?

    ids = members.map(&:driver_account_id)
    busy = on_the_road(ids)
    members = members.reject { busy.include?(it.driver_account_id) || has_vehicle?(it) }
    ids = members.map(&:driver_account_id)
    since = DriverShift.open.where(driver_account_id: ids).pluck(:driver_account_id, :started_at).to_h
    models = device_models(ids)
    reports = LiveMap::DriverReports.new(ids)
    members.map { row(it, since, models, reports) }.sort_by { it[:name].downcase }
  end

  private

  def candidates
    ActsAsTenant.with_tenant(@company) do
      [ Driver, OperatorDriver ].flat_map do |klass|
        klass.kept.active.where.not(driver_account_id: nil)
             .joins(driver_account: :location)
             .where(driver_locations: { company_id: @company.id, recorded_at: (@now - WINDOW).. }).where(ON_SHIFT)
             .includes(driver_account: :location).to_a
      end
    end
  end

  def on_the_road(account_ids)
    ActsAsTenant.without_tenant do
      day = @now.to_date
      runs = TripOccurrence.where(date: (day - 1)..day, ended_at: nil).where.not(started_at: nil).where.not(status: "cancelled")
      own = Driver.where(driver_account_id: account_ids).pluck(:id, :driver_account_id).to_h
      managed = OperatorDriver.where(driver_account_id: account_ids).pluck(:id, :driver_account_id).to_h
      found = runs.where(driver_id: own.keys).or(runs.where(operator_driver_id: managed.keys)).pluck(:driver_id, :operator_driver_id)
      found.flat_map { |driver_id, operator_driver_id| [ own[driver_id], managed[operator_driver_id] ] }.compact.to_set
    end
  end

  def has_vehicle?(member)
    return member.vehicle_id.present? if member.is_a?(OperatorDriver)

    @with_default ||= ActsAsTenant.with_tenant(@company) do
      VehicleDriverSchedule.current_at(@now.to_date, (@now.hour * 60) + @now.min).where.not(driver_id: nil).pluck(:driver_id).to_set
    end
    @with_default.include?(member.id)
  end

  # The phone of the sign-in used last.
  def device_models(account_ids)
    DriverDevice.joins(:driver_jwt).where(driver_account_id: account_ids).where.not(model: nil)
                .order(Arel.sql("driver_jwts.last_used_at DESC NULLS LAST, driver_devices.updated_at DESC"))
                .pluck(:driver_account_id, :model).uniq(&:first).to_h
  end

  def row(member, since, models, reports)
    place = member.driver_account.location
    ring = LiveMap::DeviceStatus.ring(place.device_status, place.recorded_at, @now, report: reports[member.driver_account_id])
    status = ring[:status]
    { id: member.id, kind: member.is_a?(OperatorDriver) ? "operator_driver" : "driver", name: member.name, phone: member.phone,
      on_shift_since: since[member.driver_account_id], device_model: models[member.driver_account_id],
      lat: place.lat, lng: place.lng, recorded_at: place.recorded_at, stale: place.recorded_at < @now - STALE_AFTER,
      device_status: status, location_off: ring[:location_off], source: "phone",
      speed_kmh: VehicleLivePosition::STORED_STATUSES.include?(status) ? place.speed_kmh&.round : 0,
      heading: status == "moving" ? place.heading : nil, accuracy_m: place.accuracy_m&.round }
  end
end
