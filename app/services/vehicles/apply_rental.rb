# Vehicles > Add / Edit Vehicle, Ownership: Rental. Sets up the vehicle's rental before the vehicle is saved (the
# vehicle saves it with itself): rental fields, the agreement file, or the document read of it (empty fields are
# filled from the reading, typed values win). Switching to Owned drops the rental. A reading for another plate
# needs use_anyway.
module Vehicles
  class ApplyRental < ApplicationService
    FIELDS = %i[rental_company monthly_price starts_on ends_on].freeze
    PERMITTED = [ *FIELDS, :agreement, :remove_agreement ].freeze

    def initialize(vehicle:, params: {}, document_read: nil, use_anyway: false)
      @vehicle = vehicle
      @params = params.to_h.symbolize_keys
      @read = document_read
      @use_anyway = use_anyway
    end

    def call
      return drop unless @vehicle.rented?

      rental = @vehicle.rental || @vehicle.build_rental(company_id: @vehicle.company_id)
      rental.assign_attributes(@params.slice(*FIELDS, :agreement))
      rental.remove_agreement! if ActiveModel::Type::Boolean.new.cast(@params[:remove_agreement]) && @read.nil?
      apply_reading(rental) if @read
      rental
    end

    private

    def drop
      @vehicle.rental&.mark_for_destruction
    end

    def apply_reading(rental)
      raise Error, "That read was for a #{@read.kind.humanize.downcase}" unless @read.kind == "rental_agreement"
      raise Error.new("The agreement could not be read. Remove the file or try another one", code: "read_failed") if @read.failed?
      raise Error, "The agreement is still being read" unless @read.done?

      r = @read.data
      if r[:plate].present? && @vehicle.plate.present? && r[:plate] != @vehicle.plate.delete(" ") && !@use_anyway
        raise Error, "This agreement is for #{r[:plate]}, not #{@vehicle.plate}. Use Anyway or Remove File first"
      end

      FIELDS.each { |k| rental[k] = r[k] if rental[k].blank? && r[k].present? }
      rental.document_read = @read
      rental.agreement = @read.file_copy if rental.agreement.blank? && @read.file.present?
    end
  end
end
