# A company's profile for a driver (DriverApp::CompanyProfile): Company Info and the driver's Metrics with it. Render the
# hash the service returns.
class DriverCompanyProfileBlueprint < Blueprinter::Base
  field(:key) { |h| DriverMembership.key(h[:member]) }
  field(:status) { |h| h[:member].status }
  field(:company) do |h|
    c = h[:company].decorate
    phone = c.ops_phone && Phonelib.parse(c.ops_phone).then { |p| p.valid? ? p.international : c.ops_phone }
    { id: c.id, name: c.name, display_name: c.display_name, logo: c.logo_info, initial: c.name.to_s.strip[0]&.upcase, theme_color: c.theme_color,
      verified: h[:company].verified?, email: c.ops_email, phone:, website: c.website }
  end
  field(:shown_to_customers) { |h| DriverMembership.shown_to_customers(h[:member]) }
  field(:connected) { |h| h[:connected] }
  field(:connected_on) { |h| h[:member].joined_at&.to_date if h[:member].active? }
  field(:ended_on) { |h| h[:member].left_at&.to_date if h[:member].past? }
  field(:metrics) { |h| h[:metrics] }
end
