# What the Driver app says about its drivers now (V6-B2), loaded in bulk for a list of driver accounts (four queries, none per
# driver): the shift (driver_shifts, DriverApp::Shift.states), the last status message (driver_app_statuses), the driver's own
# latest place (driver_locations) and whether a push token is registered (driver_devices; Push forgets a token Firebase no
# longer knows, so a row = the push channel is alive, Q10). LiveMap::DeviceStatus.ring turns one Report into the ring.
module LiveMap
  class DriverReports
    # shift_on / shift_since: DriverApp::Shift state; status: DriverAppStatus or nil; place_at: driver_locations.recorded_at;
    # push: a push token is registered.
    Report = Data.define(:account_id, :shift_on, :shift_since, :status, :place_at, :push) do
      # The last thing the phone sent the server (a status message or the driver's own place); the bus's position is added by
      # the caller.
      def last_at = [ status&.received_at, place_at ].compact.max
    end

    def initialize(account_ids)
      @ids = account_ids.compact.uniq
      @reports = load
    end

    def [](account_id) = account_id && @reports[account_id]

    private

    def load
      return {} if @ids.empty?

      ActsAsTenant.without_tenant do
        shifts = DriverApp::Shift.states(@ids)
        statuses = DriverAppStatus.where(driver_account_id: @ids).index_by(&:driver_account_id)
        places = DriverLocation.where(driver_account_id: @ids).pluck(:driver_account_id, :recorded_at).to_h
        pushed = DriverDevice.where(driver_account_id: @ids).distinct.pluck(:driver_account_id).to_set
        @ids.index_with do |id|
          Report.new(account_id: id, shift_on: shifts[id][:on], shift_since: shifts[id][:since], status: statuses[id], place_at: places[id],
                     push: pushed.include?(id))
        end
      end
    end
  end
end
