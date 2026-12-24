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
end
