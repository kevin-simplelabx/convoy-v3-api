# A New Trip form saved on the server as the user types (V5-F3): one row per unfinished trip, owned by one user in one company.
# The client makes the uuid. Kept until the trip is created (POST /trips { trip_draft_id }) or the user deletes it; never
# expires. Not audited: it is autosaved every second or so, and the trip itself is audited when it is created.
# == Schema Information
#
# Table name: trip_drafts
# Database name: primary
#
#  id             :uuid             not null, primary key
#  client_name    :string
#  first_saved_at :timestamptz      not null
#  first_stops    :string           default([]), not null, is an Array
#  form           :jsonb            not null
#  kind           :string
#  stops_count    :integer          default(0), not null
#  title          :string
#  trip_date      :date
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  company_id     :bigint           not null
#  user_id        :bigint           not null
#
# Indexes
#
#  index_trip_drafts_on_company_id            (company_id)
#  index_trip_drafts_on_owner_and_updated_at  (user_id,company_id,updated_at)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
class TripDraft < ApplicationRecord
  include TenantScoped

  MAX_FORM_BYTES = 200.kilobytes
  MAX_PER_USER = 50
  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  belongs_to :user

  validate :form_size

  scope :newest_first, -> { order(updated_at: :desc, id: :asc) }

  # The form keys are the prototype's: pts (stop names), title, customer, kind, date (YYYY-MM-DD), notes, price.
  # Worth keeping = stop text, title, customer, notes or a price above 0.
  def self.worth_keeping?(form)
    stops = Array(form["pts"]).map { it.to_s.strip }
    stops.any?(&:present?) || %w[title customer notes].any? { form[it].to_s.strip.present? } || form["price"].to_f > 0
  end

  # Fills the summary columns from the form.
  def summarize!
    stops = Array(form["pts"]).map { it.to_s.strip }.compact_blank
    self.title = form["title"].to_s.strip.presence
    self.client_name = form["customer"].to_s.strip.presence
    self.kind = form["kind"].to_s.strip.presence
    self.stops_count = stops.size
    self.first_stops = stops.first(2)
    self.trip_date = (Date.iso8601(form["date"].to_s) rescue nil) # rubocop:disable Style/RescueModifier
  end

  private

  def form_size
    errors.add(:form, "The unfinished trip is too big to save (200 KB at most). Shorten the notes or student lists") if form.to_json.bytesize > MAX_FORM_BYTES
  end
end
