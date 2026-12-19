# HR > Drivers: own active drivers with the pay scheme used to work out their pay, their dated scheme assignments
# (Assign Scheme, change dates or the scheme, remove) and their Pay Rate Overrides (Add Override, change, End Now,
# remove). Each change saves at once and returns the driver.
module Api
  module V1
    class PayDriversController < BaseController
      KINDS = { "schemes" => [ DriverPayScheme, :pay_scheme_id ] }.freeze
      OVERRIDE_FIELDS = %i[vehicle_type_id mode reason note starts_on ends_on].freeze

      def index
        authorize :pay, :index?
        drivers = Driver.kept.active.includes(:kyc_profile).order(:name)
        drivers = drivers.where("drivers.name ILIKE ?", "%#{Driver.sanitize_sql_like(params[:q].to_s.strip)}%") if params[:q].present?
        render json: { data: PayDriverBlueprint.render_as_hash(Pay::DriverList.call(drivers:)) }
      end

      def show
        authorize :pay, :show?
        render_driver find_driver
      end

      # POST /pay/drivers/:id/schemes { assignment: { pay_scheme_id, starts_on, ends_on } } (also /vehicle_types with vehicle_type_id)
      def create_assignment
        authorize :pay, :update?
        driver = find_driver
        model, key = KINDS.fetch(params[:kind])
        model.transaction do
          check_same_start!(model, driver, assignment_params(key)[:starts_on])
          model.create!(assignment_params(key).merge(driver:, company_id: driver.company_id))
          model.recut!(driver.id)
        end
        render_driver driver, status: :created
      end

      # PATCH /pay/drivers/:id/schemes/:assignment_id
      def update_assignment
        authorize :pay, :update?
        driver = find_driver
        model, key = KINDS.fetch(params[:kind])
        model.transaction do
          row = model.where(driver:).find(params[:assignment_id])
          check_same_start!(model, driver, assignment_params(key)[:starts_on], except: row.id)
          row.update!(assignment_params(key))
          model.recut!(driver.id)
        end
        render_driver driver
      end

      def destroy_assignment
        authorize :pay, :update?
        driver = find_driver
        model, = KINDS.fetch(params[:kind])
        model.where(driver:).find(params[:assignment_id]).destroy!
        render_driver driver
      end

      # POST /pay/drivers/:id/rate_overrides { rate_override: { vehicle_type_id, mode, reason, note, starts_on, ends_on } }
      # starts_on left out = today, or the day after the latest start when that is today or later.
      def create_override
        authorize :pay, :update?
        driver = find_driver
        attrs = override_params
        attrs[:starts_on] = Pay::DriverList.next_start(driver.pay_rate_overrides) if attrs[:starts_on].blank?
        DriverPayRateOverride.transaction do
          check_same_start!(DriverPayRateOverride, driver, attrs[:starts_on])
          DriverPayRateOverride.create!(attrs.merge(driver:, company_id: driver.company_id, set_by: current_user, set_at: Time.current))
          DriverPayRateOverride.recut!(driver.id)
        end
        render_driver driver, status: :created
      end

      # PATCH /pay/drivers/:id/rate_overrides/:override_id { rate_override: {...} } (any of the fields)
      def update_override
        authorize :pay, :update?
        driver = find_driver
        DriverPayRateOverride.transaction do
          row = driver.pay_rate_overrides.find(params[:override_id])
          check_same_start!(DriverPayRateOverride, driver, override_params[:starts_on], except: row.id)
          row.update!(override_params.merge(set_by: current_user, set_at: Time.current))
          DriverPayRateOverride.recut!(driver.id)
        end
        render_driver driver
      end

      # POST /pay/drivers/:id/rate_overrides/:override_id/end_now: ends it yesterday (or on its start day when that is later).
      def end_override
        authorize :pay, :update?
        driver = find_driver
        row = driver.pay_rate_overrides.find(params[:override_id])
        raise ApplicationService::Error.new("This override has already ended", code: "already_ended") unless row.can_end_now?

        row.end_now!(current_user)
        render_driver driver
      end

      def destroy_override
        authorize :pay, :update?
        driver = find_driver
        driver.pay_rate_overrides.find(params[:override_id]).destroy!
        render_driver driver
      end

      private

      def override_params = params.expect(rate_override: OVERRIDE_FIELDS)

      def find_driver = Driver.kept.find(params[:id])

      # One assignment a day: a start date another assignment already uses is refused (422 same_start).
      def check_same_start!(model, driver, starts_on, except: nil)
        date = Date.parse(starts_on.to_s) if starts_on.present?
        return unless date && model.where(driver:, starts_on: date).where.not(id: except).exists?

        raise ApplicationService::Error.new("Another assignment already starts on #{date.strftime('%-d %b %Y')}. Only one can apply on a day", code: "same_start")
      rescue Date::Error
        nil
      end

      def assignment_params(key) = params.expect(assignment: [ key, :starts_on, :ends_on ])

      def render_driver(driver, status: :ok)
        driver = Driver.includes(:kyc_profile, pay_schemes: :pay_scheme, pay_rate_overrides: %i[vehicle_type set_by]).find(driver.id)
        render json: { data: PayDriverBlueprint.render_as_hash(Pay::DriverList.call(drivers: [ driver ]).first, view: :detail) }, status:
      end
    end
  end
end
