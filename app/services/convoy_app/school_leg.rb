# Shared by the parent's Live Tracking (Parents::Live), the child's Home (Child::Leg) and their alert writers: which bus a
# School Bus route runs with that day, whether it is the usual bus and driver, the crew as a child or parent sees them, and
# the 10-minute "near" rule that opens the map. The route must be loaded with vehicle_changes: :vehicle and
# replacements: :vehicle (Parents::Live::INCLUDES).
module ConvoyApp
  module SchoolLeg
    NEAR = 10.minutes

    module_function

    # The bus that day: the run's, else a route replacement, else the regular one.
    def vehicle(occ, route, date) = occ&.vehicle || route.replacement_on(date)&.vehicle || regular(route, date)

    def regular(route, date) = route.vehicle_changes.select { it.effective_from <= date }.last&.vehicle

    def bus_changed?(vehicle, regular) = vehicle.present? && regular.present? && vehicle.id != regular.id

    # The run's driver when a replacement changed it (Scheduler drv / crew, route replacement), else nil.
    def relief(occ)
      return unless occ && (occ.original_driver_id || occ.original_operator_driver_id)

      occ.driver || occ.operator_driver
    end

    # The driver the relief covers for, else nil.
    def original_driver(occ)
      return unless occ

      (occ.original_driver_id && Driver.find_by(id: occ.original_driver_id)) ||
        (occ.original_operator_driver_id && OperatorDriver.find_by(id: occ.original_operator_driver_id))
    end

    # The name and photo the company shows customers (Display Name / Photo), else the driver's own.
    def shown_name(person) = (person.display_set_at && person.display_name.presence) || person.name

    def shown_photo(person)
      d = person.decorate
      person.display_set_at && person.display_photo.present? ? d.file_info(:display_photo, versions: [ :thumb ]) : d.photo_info
    end

    # Run running and the child's stop reached, or expected within 10 minutes (state near of Live Tracking, Watch Live).
    def near?(run, stop, now)
      return false unless run&.running?
      return true if stop[:reached]

      at = run.expected_at(stop)
      at.present? && at - now <= NEAR
    end

    # The child's wording of a changed bus or driver ("Today a different bus: look for X, not Y. Same route, same driver.").
    def change_text(day, vehicle:, regular:, relief:, original:)
      bus = bus_changed?(vehicle, regular)
      return unless bus || relief

      was = original ? shown_name(original) : "your usual driver"
      if bus && relief then "#{day} a different bus: look for #{vehicle.plate}, not #{regular.plate}, with a relief driver, #{shown_name(relief)}."
      elsif bus then "#{day} a different bus: look for #{vehicle.plate}, not #{regular.plate}. Same route, same driver."
      else "#{day} a relief driver, #{shown_name(relief)}, is driving your bus instead of #{was}."
      end
    end
  end
end
