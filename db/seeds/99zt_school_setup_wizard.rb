# V7-K1: a Set Up School Bus closed half way, for Continue Setup on Schools and the School Bus Dashboard. Opera Estate
# Primary: School and Bus Requirements saved and locked, the Calendar skipped, School Times answered and waiting for the
# calendar (3 of 6 steps done). Safe to run twice (found by name).
with_company("SD") do
  next if School.exists?(name: "Opera Estate Primary")

  admin = User.find_by!(email: "ops@simpledrive.sg")
  PostalGeocode.find_or_create_by!(country: "SG", postal: "437844") do |g|
    g.assign_attributes(found: true, lat: 1.3066, lng: 103.9105, address: "Opera Estate, Siglap", looked_up_at: Time.current)
  end
  wizard, = SchoolSetup::WizardStep.call(school: School.new, step: 1, user: admin,
                                         answers: { "name" => "Opera Estate Primary", "postal" => "437844", "bus_bay" => "Gate 2, beside the hall",
                                                    "contact_name" => "Mdm Lim", "contact_email" => "office@oeps.example" })
  school = wizard.school
  SchoolSetup::WizardStep.call(school:, step: 2, answers: {}, user: admin, skip: true)
  SchoolSetup::WizardStep.call(school:, step: 3, answers: {}, user: admin)
  SchoolSetup::WizardStep.call(school:, step: 4, answers: { "max_ride_minutes" => 50, "free_seats_pct" => 15 }, user: admin)
end
