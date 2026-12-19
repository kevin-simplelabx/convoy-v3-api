# Convoy Admin > Regions: open a region (drivers can pick it, sign-ups and log-ins work) or put it back to Coming soon.
# At least one region stays open (422 `last_open`). Records who switched it and when.
module Regions
  class Switch < ApplicationService
    def initialize(region:, open:, by:)
      @region = region
      @open = open
      @by = by
    end

    def call
      Country.transaction do
        Country.lock.ordered.to_a # one switch at a time, so two requests cannot close the last two regions together
        @region.reload
        return @region if @region.open == @open

        if !@open && Country.open_now.where.not(code: @region.code).none?
          raise ApplicationService::Error.new("Keep at least one region open", code: "last_open")
        end

        @region.update!(open: @open, changed_by: @by, changed_at: Time.current)
      end
      @region
    end
  end
end
