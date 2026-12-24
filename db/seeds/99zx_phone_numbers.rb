# V7-G4: a Convoy App account with a Malaysian mobile (Mobile tab: +60 12-345 6789, code 123456), so the country picker
# can be tried end to end. Idempotent.
mobile = ConvoyApp.normalize("mobile", "+60 12 345 6789")
unless AppIdentity.exists?(kind: "mobile", value: mobile)
  account = AppAccount.create!(first_name: "Nurul", last_name: "Huda", terms_accepted_at: 10.days.ago, joined_via: "mobile")
  account.identities.create!(kind: "mobile", tag: "personal", value: mobile, verified_at: 10.days.ago)
end
