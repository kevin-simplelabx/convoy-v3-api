# Tell Now / Change Time on a saved change, for the side that still waits to be told. tell: as on the save (TellTimes);
# driver_mode / others_mode "now" sends at once, others_mode "none" = Do Not Tell.
module RouteChanges
  class ChangeTell < ApplicationService
    def initialize(change, tell)
      @change = change
      @tell = tell.to_h.symbolize_keys.compact_blank
    end

    def call
      @change.with_lock do
        driver = @tell.keys.intersect?(%i[driver_mode driver_at])
        others = @tell.keys.intersect?(%i[others_mode others_at])
        raise Error.new("Pick a time, or tell them now", field: :tell) unless driver || others

        told!(:driver, "The driver has") if driver && !@change.driver_waiting?
        told!(:others, "They have") if others && !@change.others_waiting?
        times = TellTimes.new(@change, Audience.new(@change), @tell)
        # Everyone on the bus was taken off it since: there is nobody to send it to.
        @change.tell_driver_at = times.driver_at || Time.current if driver
        @change.others_mode, @change.tell_others_at = times.others if others
        @change.save!
      end
      Tell.later(@change)
      @change.reload
    end

    private

    def told!(side, who)
      raise Error.new("#{who} been told already, or there is nobody to tell", code: "not_waiting", field: :"tell.#{side}_mode")
    end
  end
end
