require "rails_helper"

# V8-B7 pass 7: the Convoy App's errors name the field to mark (error.fields: field + code + message), as whole sentences.
RSpec.describe "Convoy App error fields" do
  let!(:rachel) { app_user(mobile: "9188 2045") }
  let(:token) { rachel[1] }

  def api(verb, path, token: self.token, **params)
    public_send(verb, path, params:, headers: app_as(token), as: :json)
  end

  it "marks the Your Name fields and the terms on the profile" do
    new_token = app_token(mobile: "9100 0001")
    patch api_v1_convoy_app_profile_path, params: { profile: { first_name: "", last_name: "", accept_terms: false } }, headers: app_as(new_token), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json).to have_error_field("first_name", code: "required", message: "Enter your first name")
    expect(json).to have_error_field("last_name", code: "required", message: "Enter your last name")

    patch api_v1_convoy_app_profile_path, params: { profile: { first_name: "Sam", last_name: "Lee", accept_terms: false } }, headers: app_as(new_token), as: :json
    expect(json).to have_error_field("accept_terms", code: "must_accept")
  end

  it "marks the postal code and the child's form" do
    get postal_api_v1_convoy_app_household_path, params: { postal: "12" }, headers: app_as(token)
    expect(json).to have_error_field("postal", message: /6-digit postal code/).first

    api(:post, api_v1_convoy_app_household_path, household: { name: "Tan Family", postal: "460412", block: "", street: "Bedok North Ave 2" })
    expect(json).to have_error_field("block", code: "required", message: "Enter the block or house number and the street").first

    api(:post, api_v1_convoy_app_household_path, household: { name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2", relationship: "Mother" })
    expect(response).to have_http_status(:created)
    child = { name: "Ethan Tan", birth_date: "2016-03-14", school_name: "Bedok Green Primary School", level: "Primary 4" }
    api(:post, api_v1_convoy_app_household_dependants_path, dependant: child.merge(name: ""))
    expect(json).to have_error_field("name", code: "required", message: "Enter the full name").first

    api(:post, api_v1_convoy_app_household_dependants_path, dependant: child.merge(birth_date: 1.day.from_now.to_date.to_s))
    expect(json).to have_error_field("birth_date", message: "The date of birth must be in the past")

    api(:post, api_v1_convoy_app_household_dependants_path, dependant: child.merge(school_id: 0, school_name: ""))
    expect(json).to have_error_field("school_id", code: "not_in_list")
  end

  it "marks the password on Log In and on Set Password" do
    post email_api_v1_convoy_app_session_path, params: { email: "nobody@gmail.com", password: "x", device_id: "spec-phone" }, as: :json
    expect(json).to have_error_field("email", code: "no_account", message: /nobody@gmail.com/)

    api(:put, api_v1_convoy_app_password_path, password: "short", password_confirmation: "short")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error][:fields].pluck(:field)).to include("password")
    expect(error_fields).to all(include(:field, :code, :message))
  end

  describe "a booking" do
    let(:company) { create(:company, code: "SD", name: "SimpleDrive", accepts_personal_bookings: true, ops_phone: "+65 6123 4567") }

    it "marks who pays and how to pay" do
      company
      api(:post, "/api/v1/app/bookings", account: "personal-#{company.id}", payer: "nobody", booking: { days: [] }, agree: true)
      expect(response).to have_http_status(:unprocessable_content), json.inspect
      expect(json).to have_error_field("payer", code: "not_in_list", message: "Pick who pays").first
    end
  end
end
