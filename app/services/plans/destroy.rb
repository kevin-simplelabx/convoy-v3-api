# Delete a draft plan. It is discarded, not removed (V8-F1): Undo brings it back as it was; Plans::Purge removes it
# with its routes later.
module Plans
  class Destroy < ApplicationService
    def initialize(plan)
      @plan = plan
    end

    def call
      raise Error, "Only a draft plan can be deleted" unless @plan.state == "draft"

      @plan.discard!
    end
  end
end
