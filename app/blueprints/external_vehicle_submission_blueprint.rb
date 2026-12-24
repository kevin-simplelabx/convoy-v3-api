class ExternalVehicleSubmissionBlueprint < ApplicationBlueprint
  fields :plate, :seats, :make, :driver_name, :company_name, :paynow, :status, :vehicle_id,
         :decided_at, :created_at
  # Draper's `model` is the wrapped record, so the column is read from the object.
  field(:model) { |r| r.try(:object) ? r.object.model : r[:model] }
  field(:company_phone) { |r| PhoneNormalizer.display(r.company_phone) }
  field(:driver_phone) { |r| PhoneNormalizer.display(r.driver_phone) }
end
