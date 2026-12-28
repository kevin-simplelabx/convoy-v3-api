# HR > Rate Plans: Save / Save and Lock. The plan is sent whole (name, description, vehicle types, periods with their
# days, time ranges and rates) and replaces what was saved; a period sent with its `id` stays the same one. The order of
# the periods is their priority. Empty rates are allowed (they pay S$0; Coverage warns), and so are overlaps.
module PayRatePlans
  class Save < ApplicationService
    def initialize(plan:, params:, user:, lock: false, admin: false)
      @plan = plan
      @params = params
      @user = user
      @lock = lock
      @admin = admin
    end

    def call
      @plan.ensure_unlocked!(admin: @admin) if @plan.persisted?
      check!
      created = @plan.new_record?
      before = @plan.periods.map(&:id)
      PayRatePlan.transaction do
        @plan.assign_attributes(name: @params[:name], description: @params[:description])
        @plan.save!
        save_vehicle_types
        save_periods
        RatePeriods.save_checks!(@plan, @periods, @params[:checked_overlaps], @user)
        @plan.log_audit!([ "Saved: #{summary}", RatePeriods.order_text(before, @periods) ].compact.join(". ")) unless created
        @plan.lock!(@user) if @lock
      end
      @plan
    end

    private

    def periods_params = Array(@params[:periods]).map { |p| p.to_h.deep_symbolize_keys }

    def type_ids = Array(@params[:vehicle_type_ids]).compact_blank.map(&:to_i).uniq

    def check!
      raise Error.new("Enter a plan name, for example \"Standard rates\"", field_code: "required", field: :name) if @params[:name].to_s.strip.empty?
      raise Error.new("Pick at least one vehicle type this plan applies to", field_code: "required", field: :vehicle_type_ids) if type_ids.empty?
      raise Error.new("Add at least one period, such as Weekday or Night, with its days and times", field_code: "required", field: :periods) if periods_params.empty?
      if (at = periods_params.index { |p| p[:name].to_s.strip.empty? })
        raise Error.new("Name period #{at + 1}, for example \"Weekday\". Every period needs a name", field_code: "required", field: "periods.#{at}.name")
      end
      periods_params.each_with_index do |p, i|
        raise Error.new("Pick the days for #{p[:name].to_s.strip}. A period needs at least one day", field_code: "required", field: "periods.#{i}.days") if (PayRatePeriod::DAYS & Array(p[:days]).map(&:to_s)).empty?
        raise Error.new("Add a time for #{p[:name].to_s.strip}. A period needs at least one time range", field_code: "required", field: "periods.#{i}.ranges") if Array(p[:ranges]).empty?
      end
    end

    def save_vehicle_types
      found = VehicleType.where(id: type_ids).pluck(:id)
      raise Error.new("One of the vehicle types is not on your list any more. Pick vehicle types from the list", field_code: "not_in_list", field: :vehicle_type_ids) if found.size != type_ids.size

      @plan.plan_vehicle_types.where.not(vehicle_type_id: found).delete_all
      (found - @plan.plan_vehicle_types.pluck(:vehicle_type_id)).each { |id| @plan.plan_vehicle_types.create!(vehicle_type_id: id) }
    end

    def save_periods
      known = @plan.periods.reload.index_by(&:id)
      cols = RatePeriods.colours(periods_params, known)
      @periods = periods_params.each_with_index.map do |p, i|
        period = known.delete(p[:id].to_i) || @plan.periods.new
        period.update!(name: p[:name], days: p[:days], position: i, col: cols[i])
        save_ranges(period, p)
        save_rates(period, p)
        period
      end
      known.each_value(&:destroy!)
      @plan.periods.reset
    end

    def save_ranges(period, params)
      period.ranges.delete_all
      Array(params[:ranges]).each { |r| period.ranges.create!(start_time: r[:start_time], end_time: r[:end_time]) }
    end

    def save_rates(period, params)
      period.rates.delete_all
      Array(params[:rates]).each do |r|
        next unless type_ids.include?(r[:vehicle_type_id].to_i)

        period.rates.create!(vehicle_type_id: r[:vehicle_type_id], per_trip: r[:per_trip].presence, per_hour: r[:per_hour].presence)
      end
    end

    def summary = "#{periods_params.size} #{'period'.pluralize(periods_params.size)}, #{type_ids.size} vehicle #{'type'.pluralize(type_ids.size)}"
  end
end
