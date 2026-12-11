require "rails_helper"
require "fog/aws"

# Production keeps uploads in S3 (CarrierWave fog, config/initializers/carrierwave.rb): the download link streams the
# object, and local_file is a local copy that keeps the name (AI reader, stop photos, document copies).
RSpec.describe "Uploads in S3", type: :request do
  let(:company) { create(:company) }
  let(:pdf) { file_fixture("sample.pdf").binread }
  let(:read) { within_tenant(company) { DocumentRead.create!(kind: "log_card", file: fixture_file_upload("sample.pdf", "application/pdf")) } }

  around do |ex|
    Fog.mock!
    base = CarrierWave::Uploader::Base
    credentials = { provider: "AWS", aws_access_key_id: "id", aws_secret_access_key: "secret", region: "ap-southeast-1" }
    Fog::Storage.new(credentials).directories.create(key: "convoy-test")
    base.storage = :fog
    base.fog_credentials = credentials
    base.fog_directory = "convoy-test"
    base.fog_public = false
    ex.run
  ensure
    base.storage = :file
    CarrierWave::Storage::Fog.connection_cache.clear
    Fog::Mock.reset
    Fog.unmock!
  end

  it "stores the file in S3 and the download link streams it with its name" do
    expect(read.file.file).to be_a(CarrierWave::Storage::Fog::File)
    expect(read.file.path).to eq("document_read/file/#{read.id}/sample.pdf")

    get "/api/v1/downloads/#{within_tenant(company) { Download.token_for(read, :file) }}"

    expect(response).to have_http_status(:ok)
    expect(response.body.b).to eq(pdf)
    expect(response.media_type).to eq("application/pdf")
    expect(response.headers["Content-Disposition"]).to start_with("inline").and include('filename="sample.pdf"')
  end

  it "answers 404 when the object is gone" do
    token = within_tenant(company) { Download.token_for(read, :file) }
    read.file.file.delete

    get "/api/v1/downloads/#{token}"

    expect(response).to have_http_status(:not_found)
  end

  it "gives a local copy that keeps the name and extension" do
    copy = within_tenant(company) { DocumentRead.find(read.id) }.file.local_file

    expect(copy.original_filename).to eq("sample.pdf")
    expect(File.extname(copy.path)).to eq(".pdf")
    expect(File.binread(copy.path)).to eq(pdf)
  end
end
