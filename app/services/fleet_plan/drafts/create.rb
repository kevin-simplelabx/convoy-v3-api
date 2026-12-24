# New Draft: name, Takes Effect On, note. Its base is Live on that date; copy_from (another draft) brings that draft's moves and
# driver changes along (Starts from the open draft's changes).
module FleetPlan
  module Drafts
    class Create < ApplicationService
      def initialize(user:, name:, effective_from:, note: nil, copy_from: nil)
        @user = user
        @name = name.to_s.strip
        @date = effective_from
        @note = note.to_s.strip.presence
        @source = copy_from
      end

      def call
        raise Error.new("Give the draft a name", code: "name_required", field: :name) if @name.blank?

        date = Drafts.date!(@date)
        FleetPlanDraft.transaction do
          draft = FleetPlanDraft.create!(name: @name, note: @note, effective_from: date, created_by: @user)
          moves = @source ? @source.items.where(moved: true).pluck(:item_key, :vehicle_id).to_h : {}
          Drafts.rebase!(draft, Live.call(date:, money: false), moves:)
          @source&.drivers&.each { draft.drivers.create!(vehicle_id: it.vehicle_id, driver_id: it.driver_id) }
          draft
        end
      end
    end
  end
end
