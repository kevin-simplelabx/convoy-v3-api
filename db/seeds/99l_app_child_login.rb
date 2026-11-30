# Convoy App Child Login (D2) sample for the Tan Family: Ethan is signed in on his own "iPhone 13" with a code Rachel made
# (through ConvoyApp::ChildLogin, as the app does: Household shows "Signed in on iPhone 13", Rachel and David have the
# "Ethan signed in" alert). Lucas is off, to try Let Lucas Sign In. The child token is not kept anywhere (only its digest),
# so to try child mode: make a code as Rachel (POST /app/household/dependants/:id/child_login/code) and send it to
# POST /app/child/session. Idempotent: only when Ethan has no session.
rachel = AppIdentity.find_by!(kind: "mobile", value: ConvoyApp.normalize("mobile", "+65 9188 2045")).app_account
member = HouseholdMember.active.find_by!(app_account: rachel)
ethan = member.household.dependants.find_by!(name: "Ethan Tan")

unless ChildSession.exists?(dependant: ethan)
  Audited.audit_class.as_user(rachel) do
    qr = ConvoyApp::ChildLogin::IssueCode.call(member:, dependant: ethan)[:qr]
    ConvoyApp::ChildLogin::SignIn.call(code: qr, device: ConvoyApp::Device.new(id: "seed-ethan-iphone", name: "iPhone 13", platform: "ios"))
  end
end
puts "Convoy App Child Login: #{ChildSession.where(dependant: member.household.dependants).count} child signed in (Tan Family)"
