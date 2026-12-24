require "rails_helper"

RSpec.describe "Convoy OS Forgot Password" do
  include ActiveJob::TestHelper

  let(:company) { create(:company) }
  let!(:user) { create(:user, :admin, company:, name: "Kevin Tan", email: "kevin@simpledrive.sg") }

  def token_from(mail) = mail.text_part.body.to_s[/token=([^\s&]+)/, 1].then { CGI.unescape(it) }

  it "emails a single-use link (E8), sets the new password and signs out every device" do
    sign_in_as(user)
    perform_enqueued_jobs { post api_v1_forgot_password_path, params: { email: " Kevin@SimpleDrive.sg " }, as: :json }
    expect(response).to have_http_status(:no_content)
    mail = ActionMailer::Base.deliveries.sole
    expect(mail.to).to eq([ "kevin@simpledrive.sg" ])
    expect(mail.subject).to eq("Reset your Convoy OS password")
    expect(mail.text_part.body.to_s).to include("Hi Kevin Tan", "https://os.convoy.sg/reset-password?token=", "60 minutes")

    post api_v1_reset_password_path, params: { token: token_from(mail), password: "NewPass1!", password_confirmation: "NewPass1!" }, as: :json
    expect(response).to have_http_status(:no_content)
    expect(user.reload.valid_password?("NewPass1!")).to be(true)
    expect(user.allowlisted_jwts).to be_empty

    post api_v1_reset_password_path, params: { token: token_from(mail), password: "Again12!", password_confirmation: "Again12!" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :message)).to eq("This link has expired or was already used. Go back to Forgot Password and ask for a new link")
  end

  it "answers the same for an unknown or suspended email and sends nothing" do
    user.update!(status: "suspended")
    perform_enqueued_jobs do
      post api_v1_forgot_password_path, params: { email: "nobody@simpledrive.sg" }, as: :json
      expect(response).to have_http_status(:no_content)
      post api_v1_forgot_password_path, params: { email: user.email }, as: :json
      expect(response).to have_http_status(:no_content)
    end
    expect(ActionMailer::Base.deliveries).to be_empty
  end

  it "refuses an expired link and a weak password" do
    perform_enqueued_jobs { post api_v1_forgot_password_path, params: { email: user.email }, as: :json }
    token = token_from(ActionMailer::Base.deliveries.sole)

    post api_v1_reset_password_path, params: { token:, password: "short", password_confirmation: "short" }, as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(json.dig(:error, :details)).to have_key(:password)

    travel 61.minutes do
      post api_v1_reset_password_path, params: { token:, password: "NewPass1!", password_confirmation: "NewPass1!" }, as: :json
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
