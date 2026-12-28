# A rate plan as it is being edited, not saved: its Priority and Coverage card (RatePeriods::Summary). editing: the saved
# plan it is, so its periods keep their ids and the overlaps already checked stay checked.
module PayRatePlans
  class Draft < ApplicationService
    def initialize(params:, editing: nil)
      @list = Array(params[:periods]).map { |p| p.to_h.deep_symbolize_keys }
      @pairs = params[:checked_overlaps]
      @editing = editing
    end

    def call
      plan = PayRatePlan.new
      known = @editing ? @editing.periods.index_by(&:id) : {}
      cols = RatePeriods.colours(@list, known)
      @list.each_with_index do |p, i|
        period = plan.periods.build(id: known.delete(p[:id].to_i)&.id, name: p[:name], days: p[:days], position: i, col: cols[i])
        Array(p[:ranges]).each { |r| period.ranges.build(start_time: r[:start_time], end_time: r[:end_time]) }
      end
      RatePeriods::Summary.call(owner: plan, checks_of: @editing, pairs: @pairs)
    end
  end
end
