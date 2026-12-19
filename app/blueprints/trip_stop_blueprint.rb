class TripStopBlueprint < ApplicationBlueprint
  fields :direction, :position, :name, :return_name, :use, :address, :lat, :lng, :driver_note, :rider_note, :street_view_url, :client_site_id
  # Dry Run (V4-D1): a photo is asked at this stop; the trip stop it was copied from.
  fields :photo_asked, :source_stop_id
  field(:scheduled_time) { |s| s.scheduled_time_hm }
  field(:students) do |s|
    s.students.map { |st| st.slice(:id, :key, :position, :name, :class_name, :parent_name, :phone, :phone2, :phone2_name, :note) }
  end
  field(:photos) { |s| s.photos.map { |p| { id: p.id, position: p.position }.merge(p.decorate.file_info(:photo, versions: [ :thumb ])) } }
end
