# Mark as Told (V9-D2): the office called the driver. Who and when are kept; the driver's own card stays until they tap Got It.
#   trip_id: a run of the dialog (trips[].trip_id); left out = every driver who has not seen it. Again = nothing changes.
module RouteChanges
  class MarkTold < ApplicationService
    def initialize(change, user:, trip_id: nil)
      @change = change
      @user = user
      @trip_id = trip_id.presence
    end

    def call
      @change.with_lock do
        if @change.driver_waiting?
          raise Error.new("The driver has not been sent this change yet. Use Tell Now first", code: "not_sent", field: :trip_id)
        end

        rows = Dialog.new(@change).rows
        rows = [ rows.find { it.run.id == @trip_id.to_i } || raise(ActiveRecord::RecordNotFound, "Couldn't find the trip") ] if @trip_id
        rows.each { Knows.told!(@change, it.member, it.run, by: @user) unless it.mark&.knows? }
      end
      @change.reload
    end
  end
end
