# Every bus of one session of a bus request (BusRequests::MapReview), the best first: what the Review on Map panel shows.
class BusRequestMoveCheckBlueprint < Blueprinter::Base
  fields :date, :changes_on, :tell_driver_at
  field(:session) { |r| r.review.ask.session }
  field(:operation) { |r| r.review.ask.operation }
  field(:answer) { |r| r.review.answer }
  field(:reason) { |r| r.review.reason }
  field(:no_plan) { |r| r.review.state == "no_plan" }
  field(:plan) { |r| r.review.plan&.slice(:id, :name) }
  field(:plan_digest) { |r| r.review.plan_digest }
  field(:home) { |r| point(r.review.ask.home[:ll]).merge(postal: r.review.ask.home[:postal].presence) }
  field(:current) do |r|
    (c = r.review.current) && { route_id: c[:route], route_label: c[:label], stop_id: c[:stop_id], stop_name: c[:name], time: Clock.hm(c[:tm]), alone: c[:alone] }
  end
  field(:best) { |r| r.review.result&.dig(:best) }
  field(:straight_line_legs) { |r| r.review.result&.dig(:straight_line_legs).to_i }
  field(:list) { |r| r.review.result.to_h.fetch(:list, []).map { bus(it) } }

  def self.bus(b)
    { route_id: b[:id], route_label: b[:label], own: b[:current], ok: b[:ok], why: b[:why], seats_left: b[:free], joins_stop: b[:joins_stop], stop_name: b[:stop],
      place: b[:place], places: b[:places], time: Clock.hm(b[:tm]), start: Clock.hm(b[:start]), start_was: Clock.hm(b[:start_was]), end: Clock.hm(b[:end]),
      end_was: Clock.hm(b[:end_was]), span: b[:span], net: b[:net], cost: b[:cost], riders_changed: b[:riders_changed], largest_change: b[:largest_change],
      rows: b[:rows].map { row(it) } }
  end

  def self.row(s)
    { stop_id: s[:id], name: s[:name], **point(s[:ll]), was: Clock.hm(s[:was]), now: Clock.hm(s[:now]), change: s[:change], riders: s[:riders], tag: s[:tag] }
  end

  def self.point(ll) = { lat: ll&.first, lng: ll&.last }
end
