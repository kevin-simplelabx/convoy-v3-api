# Upload a log card (or attach the file of a log card read): it becomes the current card, the old one moves to
# Past Log Cards and a different plate is flagged. The vehicle is not changed: the FE shows what was read and the user
# ticks what goes in (PATCH /vehicles/:id).
module VehicleDocuments
  class AttachLogCard < ApplicationService
    include SourceFile

    def initialize(vehicle:, user:, file: nil, document_read: nil)
      @vehicle = vehicle
      @user = user
      @file = file
      @read = document_read
    end

    def call
      file, values = source_file(@file, @read, "log_card")
      values ||= {}

      VehicleLogCard.transaction do
        @vehicle.log_cards.current.update_all(current: false)
        @vehicle.log_cards.create!(file:, uploaded_by: @user, plate_on_card: values[:plate],
                                       plate_conflict: values[:plate].present? && values[:plate] != @vehicle.plate)
      end
    end
  end
end
