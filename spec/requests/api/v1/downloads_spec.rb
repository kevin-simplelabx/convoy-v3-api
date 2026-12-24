require "rails_helper"

# Download links open only PDF and images in the browser; any other stored type (even one the uploader's browser
# called text/html) downloads, and nosniff stops the browser guessing.
RSpec.describe "Downloads", type: :request do
  let(:company) { create(:company) }

  def download(fixture, type)
    read = within_tenant(company) { DocumentRead.create!(kind: "log_card", file: fixture_file_upload(fixture, type)) }
    get "/api/v1/downloads/#{within_tenant(company) { Download.token_for(read, :file) }}"
    expect(response).to have_http_status(:ok)
    expect(response.headers["X-Content-Type-Options"]).to eq("nosniff")
    response.headers["Content-Disposition"]
  end

  it "opens a PDF in the browser" do
    expect(download("sample.pdf", "application/pdf")).to start_with("inline")
  end

  it "downloads a file stored as HTML instead of opening it" do
    expect(download("route.csv", "text/html")).to start_with("attachment").and include('filename="route.csv"')
  end

  describe "sensitive attachments (V8-R7)" do
    let(:user) { create(:user, company:) }
    let(:attachment) do
      within_tenant(company) { create(:trip).attachments.create!(file: fixture_file_upload("sample.pdf", "application/pdf")) }
    end

    def open_as(viewer)
      token = within_tenant(company) do
        Current.set(user: viewer) { Download.token_for(Attachment.find(attachment.id), :file) }
      end
      get "/api/v1/downloads/#{token}"
      expect(response).to have_http_status(:ok)
    end

    it "logs who opened a sensitive file and when, and nothing for the others" do
      open_as(user)
      expect(within_tenant(company) { FileAccessLog.count }).to eq(0)

      attachment.update_column(:sensitive, true)
      open_as(user)
      log = within_tenant(company) { FileAccessLog.sole }
      expect(log).to have_attributes(attachment_id: attachment.id, user_id: user.id, company_id: company.id, version: nil)
      expect(log.at).to be_within(5.seconds).of(Time.current)
    end
  end
end
