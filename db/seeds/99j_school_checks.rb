# Schools to Check (C7): parents' typed school names, saved through the real child form (ConvoyApp::Households::SaveDependant).
# Mei Lin Ong (Ong Family) and Daniel Lim (Lim Family) of 99a get a Family each:
#   Greenridge Primary School / Greenridge Primary  2 parents, two spellings, one row (To Check)
#   St Stephen Bedok                                1 parent, "Looks like: St. Stephen's School" (To Check)
#   Canadian International School (Lakeside)       Added as New School by Convoy Admin (in everyone's search now)
#   Home school                                     Not a School, with a note
# Also lists the company schools made before the directory existed (School#list_in_directory runs only on save). Idempotent.
ActsAsTenant.without_tenant { School.distinct.pluck(:name) }.each { DirectorySchool.ensure!(it, source: "company") }

admin = User.find_by!(email: "admin@convoy.sg")
account = ->(kind, value) { AppIdentity.find_by!(kind:, value: ConvoyApp.normalize(kind, value)).app_account }
mei_lin = account.("email", "meilin.ong@gmail.com")
daniel = account.("mobile", "+65 9122 6688")

family = lambda do |adult, name, postal, block, street, relationship|
  adult.household || Household.create!(name:, postal:, block:, street:, created_by: adult, billing_same: true).tap do |h|
    h.members.create!(app_account: adult, status: :active, admin: true, billing_contact: true, relationship:, invited_via: :creator, joined_at: 12.days.ago)
  end
end
ong = family.(mei_lin, "Ong Family", "560215", "215", "Ang Mo Kio Ave 3", "Mother")
lim = family.(daniel, "Lim Family", "650330", "330", "Bukit Batok St 33", "Father")

[ [ ong, mei_lin, "Chloe Ong", Date.new(2018, 5, 9), "girl", "Greenridge Primary School", 9 ],
  [ lim, daniel, "Aaron Lim", Date.new(2017, 1, 22), "boy", "Greenridge Primary", 4 ],
  [ lim, daniel, "Bella Lim", Date.new(2019, 10, 3), "girl", "St Stephen Bedok", 2 ],
  [ ong, mei_lin, "Ryan Ong", Date.new(2016, 7, 30), "boy", "Canadian International School (Lakeside)", 12 ],
  [ lim, daniel, "Caleb Lim", Date.new(2020, 2, 14), "boy", "Home school", 20 ] ].each do |home, adult, name, dob, gender, school, days|
  next if home.dependants.exists?(name:)

  child = ConvoyApp::Households::SaveDependant.call(household: home, account: adult,
                                                    params: { name:, birth_date: dob, gender:, level: "Primary 1", school_name: school })
  ask = SchoolCheckAsk.find_by(dependant: child)
  next unless ask

  ask.update_columns(created_at: days.days.ago)
  ask.school_check.update_columns(last_asked_at: ask.school_check.asks.maximum(:created_at))
end

decide = lambda do |key, params|
  check = SchoolCheck.find_by(key:)
  SchoolChecks::Decide.call(check:, params:, actor: admin) if check&.to_check?
end
decide.("canadian international school (lakeside)", { status: "added" })
decide.("home", { status: "not_school", note: "Parent teaches at home; no school bus needed" })

puts "Schools to Check: #{SchoolCheck.to_check.count} to check, #{SchoolCheck.done.count} done (#{SchoolCheckAsk.count} asks)"
