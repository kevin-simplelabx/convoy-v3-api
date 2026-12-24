# Bus Attendants and Managed Bus Attendants (V8-D1). The list shows how many files of each kind there are (`files`); the
# record (view :full) lists them. NRIC files are listed only when the viewer may open them (options nric: true: the
# company switch is on and the user changes the fleet), without a link: a link is made on its own (POST …/link, 5
# minutes, logged). Licence and other files carry their link.
class AttendantBlueprint < ApplicationBlueprint
  fields :kind, :name, :email, :notes, :licence_valid_until
  field(:phone) { |r| PhoneNormalizer.display(r.phone) }
  field(:photo) { |a| a.photo_info }
  # ok | ending (within 60 days) | expired; null = no date saved.
  field(:licence_status) { |a| a.licence_status }
  field(:licence_days_left) { |a| a.licence_days_left }
  # A managed attendant's employer: a Managed Operator (operator_id + its name) or a name typed; null for own.
  field(:employer) do |a|
    next nil unless a.managed?

    { operator_id: a.employer_operator_id, name: a.employer_label, phone: PhoneNormalizer.display(a.employer_phone) }
  end
  association :usual_pickup, blueprint: AttendantPlaceBlueprint
  association :usual_dropoff, blueprint: AttendantPlaceBlueprint
  field(:files) { |a| Attendant::FILE_ROLES.to_h { |role, name| [ role, a.public_send(name).size ] } }

  view :full do
    field(:nric_files_enabled) { |a| a.company_nric_files? }
    field(:can_open_nric) { |_, o| o[:nric] == true }
    field(:documents) do |a, o|
      file = ->(f, link) { { id: f.id, name: f.name, content_type: f.content_type, size: f.byte_size, created_at: f.created_at }.merge(link ? { url: f.decorate.file_url(:file) } : {}) }
      { nric: o[:nric] ? a.nric_files.map { file.(it, false) } : nil,
        licence: a.licence_files.map { file.(it, true) },
        other: a.other_files.map { file.(it, true) } }
    end
  end
end
