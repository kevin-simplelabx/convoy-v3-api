class VehicleDecorator < ApplicationDecorator
  # Illustration used when the vehicle has no photo (assets/fleet/iso/sq/<key>.png on the front end). Size from the
  # picked type's body (Premium Coach 23 shows a coach), VIP MPV from a VIP type, tag or model.
  def default_picture
    s = size_seats.to_i
    if s.zero? || s <= 4 then "sedan-4"
    elsif s <= 7 then vip? ? "mpv-vip-6" : "mpv-6"
    elsif s <= 15 then "hiace-commuter-hr"
    elsif s <= 30 then "coaster"
    elsif s <= 44 then "coach-40"
    else "yutong-zk6117h"
    end
  end

  # Current policy in one line for the list: { insurer, ends_on, status expired | due_soon | valid | none }.
  # Always an object: no current policy gives { insurer: nil, ends_on: nil, status: "none" }.
  def insurance_summary
    p = current_insurance_policy
    return { insurer: nil, ends_on: nil, status: "none" } unless p

    { insurer: p.insurer, ends_on: p.ends_on, status: p.expiry_status }
  end

  def size_name = Vehicle::SIZE_NAMES[size]

  # { id, key, name, short, vip } of the picked type, else of the type suggested from the seats (types: the company's
  # turned-on types, loaded once per list). nil when none. See VehicleTypes::ForVehicle.
  def vehicle_type_info(types)
    t, = VehicleTypes::ForVehicle.of(object, types)
    t && { id: t.id, key: t.key, name: t.name, short: t.short, vip: t.vip }
  end

  def vehicle_type_suggested?(types) = VehicleTypes::ForVehicle.of(object, types).last

  def photo_info = file_info(:photo, versions: [ :thumb ])

  # Driver today: { id, kind own|operator|external, name, phone, photo (thumb link, nil for external) }.
  def driver_today
    d = default_driver_on(Date.current)
    if d then { id: d.id, kind: d.is_a?(Driver) ? "own" : "operator", name: d.name, preferred_name: d.preferred_name, phone: d.phone, photo: d.decorate.photo_thumb }
    elsif driver_name.present? then { id: nil, kind: "external", name: driver_name, phone: PhoneNormalizer.display(driver_phone), photo: nil }
    end
  end

  # Default driver changes still to come on an own bus: [{ starts_on, start_time, driver: { id, name } | nil }].
  def upcoming_drivers
    return [] unless own?

    driver_schedules.select { |s| s.starts_on > Date.current }.sort_by(&:sort_key)
                    .map { |s| { starts_on: s.starts_on, start_time: s.start_time_hm, driver: s.driver && { id: s.driver.id, name: s.driver.name, preferred_name: s.driver.preferred_name } } }
  end
end
