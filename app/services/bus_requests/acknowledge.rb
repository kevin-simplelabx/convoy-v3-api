# Acknowledge a mid-year request: Under Review with the answer date and an optional note, both shown to the parent.
module BusRequests
  class Acknowledge < ApplicationService
    def initialize(req, answer_by:, note:, user:)
      @req = req
      @answer_by = answer_by.presence && Date.parse(answer_by.to_s)
      @note = note.to_s.strip
      @user = user
    end

    def call
      set = BusRequests.mid_settings(@req.academic_year)
      raise Error, "Only a mid-year request waiting to be acknowledged can be acknowledged" unless @req.status == "Requested" && BusRequests.mid?(@req, set)
      raise Error.new("Pick the date the parent gets an answer by", field: :answer_by) unless @answer_by
      raise Error.new("The answer date #{Company.date_text(@answer_by)} is in the past. Pick today or later", field: :answer_by) if @answer_by < Date.current

      ApplicationRecord.transaction do
        @req.update!(status: "Under Review", acked_at: Time.current, acked_by: @user, answer_by: @answer_by, ack_note: @note.presence,
                     ack_plan_weeks: set.plan_weeks)
        @req.log!("Acknowledged. Answer expected by #{Company.date_text(@answer_by)}#{". Note to the parent: #{@note}" if @note.present?}", by: @user)
      end
      @req
    rescue Date::Error
      raise Error.new("Pick the date the parent gets an answer by", field: :answer_by)
    end
  end
end
