# Move a mid-year request's answer date with a reason the parent sees; every move is kept.
module BusRequests
  class MoveAnswer < ApplicationService
    def initialize(req, answer_by:, reason:, user:)
      @req = req
      @answer_by = answer_by.presence && Date.parse(answer_by.to_s)
      @reason = reason.to_s.strip
      @user = user
    end

    def call
      set = BusRequests.mid_settings(@req.academic_year)
      raise Error, "Only a mid-year request under review has an answer date to move" unless @req.status == "Under Review" && BusRequests.mid?(@req, set)
      raise Error.new("Pick the new answer date", field: :answer_by) unless @answer_by
      raise Error.new("The answer date is already #{Company.date_text(@answer_by)}. Pick a different date", field: :answer_by) if @answer_by == current
      raise Error.new("The new date #{Company.date_text(@answer_by)} is in the past. Pick today or later", field: :answer_by) if @answer_by < Date.current
      raise Error.new("Add the reason for the new date. The parent sees it", field: :reason) if @reason.blank?

      ApplicationRecord.transaction do
        @req.answer_moves.create!(from_date: current, to_date: @answer_by, reason: @reason, moved_at: Time.current, moved_by: @user)
        @req.update!(answer_by: @answer_by, acked_at: @req.acked_at || Time.current, acked_by: @req.acked_by || @user)
        @req.log!("Answer date moved to #{Company.date_text(@answer_by)}. Reason: #{@reason}", by: @user)
      end
      @req
    rescue Date::Error
      raise Error.new("Pick the new answer date", field: :answer_by)
    end

    private

    def current
      @current ||= @req.answer_by || BusRequests.clock(@req, BusRequests.mid_settings(@req.academic_year), Date.current, BusRequests::Days.new)&.dig(:by)
    end
  end
end
