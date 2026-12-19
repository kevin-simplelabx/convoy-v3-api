# V5-A4 Convoy Admin > Sign-ups: companies "Using Convoy" from their first ended run (activated_at), UENs on SimpleDrive and
# Island Coaches (Harbourline Coaches stays New, no UEN), and one suspended Driver account: Ahmad Rahim (+65 9255 8812, drove
# for SimpleDrive before; signing in answers 403 suspended). Eric Pang's pending Island Coaches invitation is the pending
# connection. Safe to run twice.
Companies::Activate.backfill!
{ "SD" => "201912345K", "ICS" => "200811890W" }.each { |code, uen| Company.find_by(code:)&.update!(uen:) }

admin = User.find_by!(email: "admin@convoy.sg")
ahmad = DriverAccount.find_or_create_by!(phone: "+6592558812") do |a|
  a.assign_attributes(name: "Ahmad Rahim", email: "ahmad.rahim@gmail.com", country: "SG", phone_verified_at: 300.days.ago, created_at: 300.days.ago)
end
with_company("SD") do
  Driver.find_or_initialize_by(phone: ahmad.phone).tap do |d|
    next if d.persisted?

    d.update!(name: "Ahmad Rahim", status: :past, driver_account: ahmad, invited_at: 300.days.ago, responded_at: 290.days.ago,
              joined_at: 299.days.ago, left_at: 290.days.ago)
  end
end
DriverAccounts::Suspend.call(account: ahmad, by: admin, reason: "Licence expired; asked to upload a new one") unless ahmad.suspended?
