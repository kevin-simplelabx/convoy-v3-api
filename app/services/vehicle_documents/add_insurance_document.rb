# Add an insurance file to the vehicle's current policy (created when there is none): tagged with its kind, a different
# plate flagged. The policy and the vehicle are not changed: the FE merges the reads of the files (first file with a field
# wins), shows the review table and the user ticks what goes in (PATCH the policy / the vehicle).
module VehicleDocuments
  class AddInsuranceDocument < ApplicationService
    include SourceFile

    def initialize(vehicle:, file: nil, document_read: nil, kind: nil)
      @vehicle = vehicle
      @file = file
      @read = document_read
      @kind = kind
    end

    def call
      file, values = source_file(@file, @read, "insurance")
      values ||= {}

      VehicleInsurancePolicy.transaction do
        policy = @vehicle.current_insurance_policy || @vehicle.insurance_policies.create!(current: true)
        plate = values[:plate]
        policy.documents.create!(
          file:, kind: @kind.presence || values[:kind] || "other", plate_on_document: plate,
          plate_differs: plate.present? && @vehicle.plate.present? && plate != @vehicle.plate
        )
      end
    end
  end
end
