# Operator Pay › Save & Lock: the pay scheme, part months, break months and the default prices per bus size.
module OperatorPays
  class Save < ApplicationService
    def initialize(school, params, user:)
      @school = school
      @p = params
      @user = user
    end

    def call
      SchoolSetup.ensure_unlocked!(school: @school, section: :operator_pay)
      paid = Array(@p[:paid_months]).map(&:to_i).select { it.between?(1, 12) }.uniq.sort
      raise Error.new("Pick at least one paid month for #{@school.name}. Only the months you tick are paid to the operator", field_code: "required", field: :paid_months) if @p[:scheme] != "all" && paid.empty?
      if @p[:scheme] == "part" && !(@p[:part_pct].to_s.match?(/\A\d+(\.\d+)?\z/) && @p[:part_pct].to_d <= 100)
        raise Error.new("Enter the part-pay percentage as a number from 0 to 100. #{@p[:part_pct].presence || 'It is empty'} is not one", field: :part_pct)
      end

      SchoolOperatorPay.transaction do
        settings = @school.operator_pay || @school.build_operator_pay
        settings.update!(@p.slice(:scheme, :part_pct, :part_basis, :break_pay, :earn_by, :grace_start_days, :deduct_days).compact
                           .merge(paid_months: paid, break_months: Array(@p[:break_months]).map(&:to_i).select { it.between?(1, 12) }.uniq.sort, updated_by: @user))
        rates
        SchoolSetup.lock!(school: @school, section: :operator_pay, user: @user)
        settings
      end
    end

    private

    def rates
      @school.bus_size_rates.delete_all
      Array(@p[:rates]).each_with_index do |r, i|
        label = SchoolBus::BUS_TYPES.dig(r[:bus_type], :label) || r[:bus_type]
        rider = [ r[:base_price], r[:riders_included], r[:per_rider] ]
        if r[:rider_on] && rider.any?(&:present?) && rider.any?(&:blank?)
          raise Error.new("#{label}: enter the base price, riders included and extra per rider. One of the three is empty", field_code: "required", field: "rates.#{i}.base_price")
        end
        raise Error.new("#{label}: keep at least one pricing option on, Fixed monthly or Per rider", field: "rates.#{i}.fixed_on") unless r[:fixed_on] || r[:rider_on]

        @school.bus_size_rates.create!(r.slice(:bus_type, :fixed_on, :monthly, :rider_on, :base_price, :riders_included, :per_rider, :ba_operator, :ba_us)
                                         .merge(default_mode: r[:fixed_on] && r[:rider_on] ? (r[:default_mode] || "fixed") : (r[:rider_on] ? "rider" : "fixed")))
      end
    end
  end
end
