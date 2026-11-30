# A child of the Household. status = the bus badge (ConvoyApp::Households::BusService; "No Bus Yet" until a request exists);
# pass statuses: (BusService.statuses) and child_logins: (ChildLogin.states) when rendering every child, to read once.
# child_login = the Child Login line { state: off | waiting | signed_in, device, since }. Load with
# includes(school_check: :directory_school) for school_note.
class DependantBlueprint < Blueprinter::Base
  identifier :id
  fields :name, :first_name, :birth_date, :level, :gender, :student_id, :medical_tags, :medical_note

  # school.id = a directory school (GET /app/schools); nil while a typed name is not on the list (school_note says so).
  field(:school) { |d| { id: d.directory_school_id, name: d.school_name, listed: d.directory_school_id.present? } }
  field(:school_note, &:school_note)
  field(:photo) { |d| d.photo_info }
  field(:child_login) { |d, o| (o[:child_logins] || ConvoyApp::ChildLogin.states([ d.id ]))[d.id] }
  field(:status) { |d, o| o[:statuses] ? o[:statuses][d.id] || ConvoyApp::Households::BusService::NONE : ConvoyApp::Households::BusService.status(d) }
end
