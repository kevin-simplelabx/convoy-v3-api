class TripStopBlueprint < ApplicationBlueprint
  extend PlaceBlueprint

  # The stop over every revision of the trip (V9-R2); its row's own id is never sent.
  field(:id) { |s| s.line_id }
  fields :direction, :position, :name, :return_name, :use, :address, :lat, :lng, :driver_note, :rider_note, :street_view_url, :client_site_id
  # V8-C1: the place picked (Reset Pin), address_by_hand, one note for driver and riders unless notes_split.
  place_fields notes_split: true
  # Dry Run (V4-D1): a photo is asked at this stop; the trip stop it was copied from.
  fields :photo_asked, :source_stop_id
  # V7-R6: road pins to the next stop in this direction ([] = the router's road).
  field(:vias) { |s| s.vias }
  field(:scheduled_time) { |s| s.scheduled_time_hm }
  # V7-G2: which of the trip's schools the stop / student is for (client id; null = none for a stop, the first school
  # for a student).
  field(:school_client_id) { |s| s.school_client_id }
  field(:students) do |s|
    s.students.map do |st|
      st.slice(:id, :key, :position, :name, :class_name, :parent_name, :phone, :phone2, :phone2_name, :note).merge(school_client_id: st.school_client_id)
    end
  end
  field(:photos) { |s| s.photos.map { |p| { id: p.id, position: p.position }.merge(p.decorate.photo_info) } }
end
