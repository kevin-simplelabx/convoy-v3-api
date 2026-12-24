require "rails_helper"

RSpec.describe "School Bus error fields (V8-B7)" do
  let(:company) { create(:company) }
  let(:school) { within_tenant(company) { School.create!(name: "St. Stephen's School") } }
  let(:year) do
    ActsAsTenant.with_tenant(company) { AcademicYears::Create.call(school:, start_year: 2027, start_month: 1) }
  end

  before { sign_in_as(create(:user, :admin, company:)) }

  it "names the term and the date of the calendar" do
    put calendar_api_v1_academic_year_path(year),
        params: { operating_days: [ 1, 2 ], structure: "semester", period_count: 2,
                  terms: [ { starts_on: "2027-01-04", ends_on: "2027-05-28" }, { starts_on: "2027-01-04", ends_on: "2027-11-26" } ] }, as: :json

    expect(json).to have_error_field("terms[1].starts_on")
  end

  it "names the policy field" do
    post api_v1_school_policy_path(school), params: { effective_on: "2020-01-01" }, as: :json

    expect(json).to have_error_field("effective_on", message: /is in the past/)
  end

  it "names the point of a stop" do
    post api_v1_stops_path, params: { stop: { name: "Gate", points: [ { lat: 1.3, lng: 103.8, usage: "both", sizes: [] } ] } }, as: :json

    expect(json).to have_error_field("points[0].sizes")
  end

  it "names the setup wizard answer" do
    post wizard_api_v1_schools_path, params: { answers: { name: "" } }, as: :json

    expect(json).to have_error_field("answers.name")
  end
end
