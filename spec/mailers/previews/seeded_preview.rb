# The seeded SimpleDrive company for the business email previews (/rails/mailers, development). The mail is rendered
# inside the tenant (a mailer call is lazy: it would otherwise run after the block).
module SeededPreview
  def self.company = Company.find_by!(code: "SD")
  def self.with(&) = ActsAsTenant.with_tenant(company) { Time.use_zone(company.timezone) { yield.message } }
end
