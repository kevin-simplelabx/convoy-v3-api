# New External Vehicle (Scheduler and External Vehicles): the bus, its driver and the company it is hired from.
# The company is optional and matched by name (created when new, phone and PayNow updated); a new vehicle must fit
# under the company's external vehicle cap. Passing vehicle_id edits that external vehicle instead.
# Company fields (phone, paynow_uen, cost_per_trip, cost_per_day, valid_until) apply to every bus of the company.
# Review and Add passes submission_id: the driver's answer is marked added and the bus marked as from the Share Form.
module ExternalVehicles
  class Create < ApplicationService
    COMPANY_FIELDS = %i[phone paynow_uen cost_per_trip cost_per_day valid_until].freeze

    def initialize(params:, company:, user: nil)
      @params = params
      @company = company
      @user = user
    end

    def call
      plate = @params[:plate].to_s.strip
      raise Error.new("Enter the licence plate", field_code: "required", field: :plate) if plate.blank?

      Vehicle.transaction do
        vehicle = @params[:vehicle_id].present? ? Vehicle.external.kept.find(@params[:vehicle_id]) : new_vehicle
        previous = vehicle.operator
        operator = company_for(previous, plate)
        operator.assign_attributes(@params.fetch(:company, {}).slice(*COMPANY_FIELDS).compact_blank)
        raise Error.for(operator, prefix: "company") unless operator.valid?

        operator.save!
        attrs = { plate:, seats: @params[:seats].presence, driver_name: @params[:driver_name],
                  driver_phone: @params[:driver_phone], operator: }
        %i[make model].each { |key| attrs[key] = @params[key].to_s.strip.presence if @params.key?(key) }
        vehicle.update!(attrs)
        NameCompany.call(from: previous, into: operator) if previous&.name_unknown? && previous.id != operator.id
        take_submission(vehicle)
        vehicle
      end
    end

    private

    # A name: the external company on file under it (any case), else the bus's unnamed record takes the name, else a new
    # company. Blank: the bus's own unnamed record. Left out on an edit: the company it already has.
    def company_for(current, plate)
      name = @params.dig(:company, :name).to_s.strip
      return current if current && !@params[:company]&.key?(:name)
      return current&.name_unknown? ? current : Operator.unnamed_for(plate) if name.blank?

      found = Operator.external_named(name)
      return found unless found.new_record? && current&.name_unknown?

      current.name = name
      current
    end

    def take_submission(vehicle)
      return if @params[:submission_id].blank?

      submission = ExternalVehicleSubmission.pending.find(@params[:submission_id])
      submission.decide!(:added, user: @user, vehicle:)
      vehicle.update!(source: "share_form")
    end

    def new_vehicle
      cap = @company.external_vehicle_cap
      if Vehicle.external.kept.count >= cap
        raise Error, "All #{cap} external vehicle slots are used. Remove one in External Vehicles, or ask Convoy to raise the limit"
      end

      Vehicle.new(tags: [ "External" ])
    end
  end
end
