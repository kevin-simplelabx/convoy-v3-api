# Review on Map (V9-E1): one session of an open request on a date, with every bus (RouteFit::MoveCheck). Read only: the
# stored answers of the list stay as they are. date = as on the screen: the start or move date, the last day of a Stop
# Service (the routes differ from the day after). A renewal whose child already rides is Covered in the list: nothing to
# review. `changes_on` = the day the route plan is read for, today when it has passed.
module BusRequests
  class MapReview < ApplicationService
    # tell_driver_at: when the drivers hear about it unless the office picks another time; nil = now.
    Result = Data.define(:date, :changes_on, :review, :tell_driver_at)
    NAMES = { "AM" => "morning", "PM" => "afternoon" }.freeze

    def initialize(req, session:, date: nil, at: nil)
      @req = req
      @session = session.to_s.upcase
      @date = date
      @at = at
    end

    def call
      raise Error.new("Pick the morning (AM) or the afternoon (PM)", field: :session, field_code: @session.empty? ? "required" : "not_in_list") unless NAMES.key?(@session)

      answers = BusAnswers.new(@req.school)
      raise Error.new("This request is #{@req.live_status}. There is no bus to pick any more", code: "not_open") unless answers.open?(@req)

      stays = answers.stays_on(@req)
      raise Error.new("#{@req.child_name} already rides #{stays} and stays on it. Accept the renewal without a review", code: "covered") if stays

      date = day
      ask = Sessions.of(@req, date:).find { it.session == @session }
      raise Error.new("This request does not change the #{NAMES[@session]} bus", field: :session) unless ask

      Result.new(date:, changes_on: answers.from(ask.on), review: answers.review(@req, [ ask ], at: places).sole,
                 tell_driver_at: RouteChanges.last_working_day_at(answers.from(ask.on)))
    end

    private

    def day
      @date.present? ? Date.iso8601(@date.to_s) : Sessions.date(@req)
    rescue Date::Error
      raise Error.new("Enter the date like 2026-11-02", field: :date)
    end

    # { route id => place }. A route that is not in the plan of the date is ignored; a place past the end is the last one.
    def places
      return {} if @at.blank?

      list = @at.respond_to?(:to_unsafe_h) ? @at.to_unsafe_h : {}
      if list.empty? || list.values.any? { !it.to_s.match?(/\A\d{1,3}\z/) }
        raise Error.new("Send the place of the new stop as at[route_id]=0 for the first, 1 for the second", field: :at)
      end

      list.to_h { |id, place| [ id.to_i, place.to_i ] }
    end
  end
end
