# Settings of the Public Booking Form. Rendered from PublicBookingForms::Settings; `can_edit` comes from the controller.
class PublicBookingFormBlueprint < Blueprinter::Base
  BASE_URL = ENV.fetch("PUBLIC_BOOKING_FORM_URL", "https://convoy.sg")

  field(:enabled) { |s| s.form.enabled }
  field(:slug) { |s| s.form.slug }
  field(:url) { |s| "#{BASE_URL}/#{s.form.slug}/booking" }
  field(:old_slugs) { |s| s.form.old_slugs }
  field(:saved) { |s| s.form.persisted? }
  field(:show_estimate) { |s| s.form.show_estimate }
  # nil = the company's default card; `card` is the one that prices the form now.
  field(:rate_card_id) { |s| s.card && !s.card.default_card? ? s.card.id : nil }
  field(:card) { |s| s.card && { id: s.card.id, name: s.card.name, default: s.card.default_card? } }
  field(:rate_cards) do |s|
    s.cards.map { |c| { id: c.id, name: c.name, default: c.default_card?, priced_vehicle_type_ids: s.priced_ids(c) } }
  end
  field(:vehicle_type_ids) { |s| s.vehicle_type_ids }
  field(:vehicle_types) do |s|
    priced = s.priced_ids(s.card)
    s.types.map { |t| t.brief.merge(label: t.label, offered: s.vehicle_type_ids.include?(t.id), priced: priced.include?(t.id)) }
  end
  field(:requests_count) { |s| s.requests_count }
  field(:set_by) { |s| s.form.set_by && { id: s.form.set_by.id, name: s.form.set_by.shown_name } }
  field(:set_at) { |s| s.form.set_at }
  field(:can_edit) { |_s, o| o[:can_edit] }
end
