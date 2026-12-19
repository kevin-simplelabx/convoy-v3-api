# V5-D1: Live Ops views for SimpleDrive — "Google Shuttles" shared with the company (made by ops@) and a private view of
# St. Stephen's School (its School Bus routes) for dispatch@, plus dispatch@'s tabs (school first, opens on it). Found by
# name, so a second run changes nothing.
with_company("SD") do
  ops = User.find_by!(email: "ops@simpledrive.sg")
  dispatch = User.find_by!(email: "dispatch@simpledrive.sg")
  google = Client.kept.company.find_by!(name: "Google Asia Pacific")
  school = School.find_by!(name: "St. Stephen's School").client

  shared = LiveView.find_or_create_by!(name: "Google Shuttles") { it.assign_attributes(client: google, share: "all", created_by: ops) }
  mine = LiveView.find_or_create_by!(name: "SSS buses") { it.assign_attributes(client: school, share: "me", created_by: dispatch) }
  LiveViewPref.find_or_create_by!(user: dispatch) { it.assign_attributes(view_ids: [ mine.id, shared.id ], last_view_id: mine.id) }
end
