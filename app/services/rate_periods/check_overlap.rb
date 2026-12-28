# The buttons of an overlap in Priority and Coverage. keep "used" (Keep Peak): the order stays. keep "other" (Use Sunday):
# the other period moves just above the used one. Either way the pair counts as checked until its days or times change.
module RatePeriods
  class CheckOverlap < ApplicationService
    KEEP = %w[used other].freeze

    def initialize(owner:, used_id:, other_id:, keep:, user:)
      @owner = owner
      @used_id = used_id.to_i
      @other_id = other_id.to_i
      @keep = keep.to_s
      @user = user
    end

    def call
      raise Error.new("Pick which period to use: \"used\" keeps the order, \"other\" moves the other one above", field: :keep, field_code: "not_in_list") unless KEEP.include?(@keep)

      overlap = @owner.period_priority.overlaps.find { it.used.id == @used_id && it.other.id == @other_id }
      raise Error.new("These two periods do not overlap this way any more. Open the page again to see the current order", code: "not_overlapping") if overlap.nil?

      @owner.transaction do
        @keep == "other" ? use_other(overlap) : keep_used(overlap)
      end
      @owner
    end

    private

    def keep_used(o)
      RatePeriods.check!(@owner, o.used, o.other, @user)
      log("Overlap checked: #{o.used.name} stays above #{o.other.name}")
    end

    def use_other(o)
      list = @owner.periods.sort_by(&:position)
      list.insert(list.index(o.used), list.delete(o.other))
      list.each_with_index { |p, i| p.update!(position: i) }
      RatePeriods.check!(@owner, o.other, o.used, @user)
      log("#{o.other.name} moved above #{o.used.name}. Priority: #{list.map(&:name).join(', ')}")
    end

    def log(comment) = @owner.audits.create!(action: "update", comment:, audited_changes: {})
  end
end
