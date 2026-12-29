# The bus of each session of a request being accepted or confirmed (V9-E2 / E3): the one the office picked on the map, with the
# place of the new stop, else the best one that day (RouteFit::MoveCheck, as the panel shows it).
#   picks: { "AM" => { route_id:, place:, stop_name: }, "PM" => … }; stop: the name of the new stop at the request's address.
# strict (one request, on the map): refused when a session has a route plan and no bus, or not the bus picked, can take the
# child. Otherwise (many at once, Re-offer) the best bus is used, or none. No plan on the date, or a home not on the map: no
# bus, and the child is added when the routes are planned.
# `save!` keeps them on the request's sessions, where the seat is held (picked_*).
module BusRequests
  class Picks
    # bus: the MoveCheck result picked (for leave: the bus the child comes off), or nil. answer: BusAnswers' word.
    Pick = Data.define(:ask, :bus, :answer, :stop_name)
    WHEN = { "AM" => "morning", "PM" => "afternoon" }.freeze

    def initialize(answers, req, date:, picks: nil, stop: nil, strict: true)
      @req = req
      @asks = Sessions.of(req, date:)
      @picks = strict ? read(picks) : (picks || {})
      @stop = stop.to_s.strip.presence
      @strict = strict
      @reviews = answers.review(req, @asks, at: @picks.values.select { it[:place] }.to_h { [ it[:route_id], it[:place] ] })
    end

    def list = @list ||= @reviews.map { Pick.new(ask: it.ask, bus: bus(it), answer: it.answer, stop_name: stop_name(it.ask)) }

    # Sessions with a route plan and no bus for the child.
    def without_bus = list.select { it.bus.nil? && it.answer == "no_bus" }.map { it.ask.session }

    def save!
      rows = self.class.rows(@req, list.to_h { [ it.ask.session, it.ask.operation ] })
      rows.except(*list.map { it.ask.session }).each_value { self.class.write(it, nil) }
      list.each { self.class.write(rows[it.ask.session], it.bus, stop_name: it.stop_name) }
    end

    # { session => row } as they are now, made when missing: BusRequestAnswersJob may have written them since the request was read.
    # operations: { session => operation }.
    def self.rows(req, operations)
      now = Time.current
      new = operations.map { |session, operation| { company_id: req.company_id, bus_request_id: req.id, session:, operation:, created_at: now, updated_at: now } }
      BusRequestSession.insert_all(new, unique_by: %i[bus_request_id session]) if new.any?
      req.sessions.reset
      req.sessions.index_by(&:session).each { |session, row| row.operation = operations[session] if operations[session] }
    end

    # The buses kept on a request, as `picks`.
    def self.of(req)
      req.sessions.select(&:picked?).to_h { |s| [ s.session, { route_id: s.picked_route_id, place: s.picked_place, stop_name: (s.picked_stop_name unless s.picked_joins_stop) } ] }
    end

    # bus: { id:, label:, joins_stop:, stop:, place:, net: }, or nil: no bus.
    def self.write(row, bus, stop_name: nil)
      row.update!(picked_route_id: bus&.dig(:id), picked_route_label: bus&.dig(:label), picked_joins_stop: bus && bus[:joins_stop], picked_place: bus&.dig(:place),
                  picked_stop_name: (bus[:joins_stop] ? bus[:stop] : stop_name if bus), picked_net_minutes: bus&.dig(:net), picked_at: bus && Time.current)
    end

    private

    # { session => { route_id:, place: (nil = Convoy's own), stop_name: } }
    def read(picks)
      list = (picks.presence || {}).to_h.transform_keys { it.to_s.upcase }.transform_values { it.to_h.symbolize_keys }.reject { |_, p| p.compact_blank.empty? }
      list.to_h do |session, p|
        fail!("This request does not change the #{WHEN[session] || session} bus", session) unless @asks.any? { it.session == session }
        fail!("Pick the place of the new stop: 0 for the first, 1 for the second", session, "place") unless p[:place].blank? || p[:place].to_s.match?(/\A\d{1,3}\z/)
        [ session, { route_id: p[:route_id].presence&.to_i, place: p[:place].presence&.to_i, stop_name: p[:stop_name].to_s.strip.presence } ]
      end
    end

    def bus(review)
      return review.result && review.result[:list].first if review.ask.operation == "leave"

      wanted = @picks.dig(review.ask.session, :route_id)
      return review.best unless @strict || wanted

      found = wanted && review.result&.dig(:list)&.find { it[:id] == wanted }
      return found&.dig(:ok) ? found : review.best unless @strict

      check!(review, wanted, found)
      found || review.best
    end

    def check!(review, wanted, found)
      session = review.ask.session
      if review.answer == "no_bus"
        fail!("No bus can take the #{WHEN[session]} trip. Pick another date, change the route, or decline", session, code: "no_bus")
      elsif wanted && found.nil?
        fail!("The #{WHEN[session]} bus picked does not run on #{Company.date_text(review.ask.on)}. Pick one from the list", session, "route_id", code: "not_in_list")
      elsif wanted && !found[:ok]
        why = found[:why].first
        text = why[:code] == "full" ? "no free seat" : "the trip takes #{why[:minutes]} min, the limit is #{why[:max]}"
        fail!("#{found[:label]} cannot take the child: #{text}. Pick another bus", session, "route_id", code: why[:code])
      end
    end

    # A new child's drop-off point is another place: `stop` names the one at the pick-up.
    def stop_name(ask)
      mine = @picks.dig(ask.session, :stop_name)
      mine || (@stop unless ask.session == "PM" && @req.dropoff_postal) || ask.stop_name
    end

    def fail!(text, session, key = nil, code: nil)
      raise ApplicationService::Error.new(text, field: [ "pick", session, key ].compact.join("."), field_code: code)
    end
  end
end
