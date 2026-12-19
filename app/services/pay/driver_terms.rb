# What a driver is paid on, day by day: the pay scheme (their assignment that day; with no assignments at all, the
# default scheme; with assignments that don't cover the day, none) and the Pay Rate Override in force (nil = each job
# is paid by the type of its bus). Built once for a range, then asked per date.
module Pay
  class DriverTerms
    def initialize(driver, from:, to:)
      @schemes = driver.pay_schemes.where(starts_on: ..to).where("ends_on IS NULL OR ends_on >= ?", from).includes(:pay_scheme).to_a
      @any_scheme = @schemes.any? || driver.pay_schemes.exists?
      @overrides = driver.pay_rate_overrides.where(starts_on: ..to).where("ends_on IS NULL OR ends_on >= ?", from).includes(:vehicle_type).to_a
      @default = PayScheme.kept.find_by(is_default: true) unless @any_scheme
    end

    def scheme_on(date)
      return @default unless @any_scheme

      pick(@schemes, date)&.pay_scheme&.then { |s| s.discarded? ? nil : s }
    end

    def override_on(date) = pick(@overrides, date)

    # The override on a date for Pay::Engine, or nil.
    def engine_override_on(date)
      o = override_on(date)
      o && Engine::Override.new(vehicle_type_id: o.vehicle_type_id, mode: o.mode, name: o.vehicle_type.name)
    end

    private

    def pick(rows, date) = rows.select { |r| r.starts_on <= date && (r.ends_on.nil? || r.ends_on >= date) }.max_by(&:starts_on)
  end
end
