# Convoy App accounts. Log In: Mobile tab = the mobile + code 123456; Email tab = the personal email + password
# Convoy123! (only accounts with one); Work tab = the work email + code 123456 (no password, ever). Platform-wide, not per
# company; every identity is verified and the profile is complete (name, terms accepted). Personas follow the HTML ("Who
# Is Signed In"); the last two show the other Secure-your-account card wordings:
#   Rachel Tan     +65 9188 2045 + rachel.tan@gmail.com, password   parent (David is her husband in the Tan Family)
#   David Tan      +65 9177 3301                                    parent (card: no personal email)
#   Rachel Tan     rachel.tan@google.com (work email only)          Google staff shuttle rider (HTML "staff"; card: work only)
#   Priya Nair     +65 9166 7720 + priya_nair@moe.edu.sg            St. Stephen's School teacher (HTML "school-staff"; the HTML
#                                                                   gives her Rachel's mobile, but a mobile belongs to one account)
#   Mei Lin Ong    meilin.ong@gmail.com, password                   signed up by email, skipped the mobile (card: no mobile); Time Format 24-hour (V9-A1)
#   Daniel Lim     +65 9122 6688 + daniel.lim@gmail.com             no password yet (card: set a password; Email tab answers
#                                                                   no_password, Forgot Password sets one)
#   Alex Wong      alex.wong@mapletree.com.sg (work only, Work tab)  nothing linked: Request Access card (no request yet)
#   Jason Lee      jason.lee@marinabaysands.com (work only)         asked for access already (99i: routed to SimpleDrive)
# Dates follow today: work emails were verified a few months ago, so they are not yet due for re-verification.
PASSWORD = "Convoy123!".freeze
accounts = [
  { first_name: "Rachel", last_name: "Tan", identities: [ [ "mobile", "personal", "+65 9188 2045" ], [ "email", "personal", "rachel.tan@gmail.com" ] ],
    password: PASSWORD, joined_via: "mobile" },
  { first_name: "David", last_name: "Tan", identities: [ [ "mobile", "personal", "+65 9177 3301" ] ], joined_via: "mobile" },
  { first_name: "Rachel", last_name: "Tan", identities: [ [ "email", "work", "rachel.tan@google.com" ] ], joined_via: "work" },
  { first_name: "Priya", last_name: "Nair", identities: [ [ "mobile", "personal", "+65 9166 7720" ], [ "email", "work", "priya_nair@moe.edu.sg" ] ], joined_via: "mobile" },
  { first_name: "Mei Lin", last_name: "Ong", identities: [ [ "email", "personal", "meilin.ong@gmail.com" ] ], password: PASSWORD, joined_via: "email", time_format: "24" },
  { first_name: "Daniel", last_name: "Lim", identities: [ [ "mobile", "personal", "+65 9122 6688" ], [ "email", "personal", "daniel.lim@gmail.com" ] ], joined_via: "mobile" },
  { first_name: "Alex", last_name: "Wong", identities: [ [ "email", "work", "alex.wong@mapletree.com.sg" ] ], joined_via: "work" },
  { first_name: "Jason", last_name: "Lee", identities: [ [ "email", "work", "jason.lee@marinabaysands.com" ] ], joined_via: "work" }
]

accounts.each do |attrs|
  rows = attrs[:identities].map { |kind, tag, value| [ kind, tag, ConvoyApp.normalize(kind, value) ] }
  account = AppIdentity.find_by(kind: rows.first[0], value: rows.first[2])&.app_account || AppAccount.new
  account.assign_attributes(first_name: attrs[:first_name], last_name: attrs[:last_name], terms_accepted_at: account.terms_accepted_at || 30.days.ago,
                             joined_via: attrs[:joined_via], time_format: attrs[:time_format] || account.time_format)
  # Set once (a re-run keeps it, so no audit row or reset token is spoiled)
  account.assign_attributes(password: attrs[:password], password_set_at: Time.current) if attrs[:password] && !account.valid_password?(attrs[:password])
  account.save!
  rows.each_with_index do |(kind, tag, value), i|
    account.identities.find_or_create_by!(kind:, value:) { |identity| identity.assign_attributes(tag:, verified_at: tag == "work" ? (90 + i).days.ago : 30.days.ago) }
  end
end
