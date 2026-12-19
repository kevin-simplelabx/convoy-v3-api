# A Trip form draft (V5-F3). The list view is the summary for the strip; :full adds the form to load into New Trip.
class TripDraftBlueprint < ApplicationBlueprint
  identifier :id
  fields :title, :client_name, :kind, :stops_count, :first_stops, :trip_date, :first_saved_at, :updated_at

  view :full do
    field :form
  end
end
