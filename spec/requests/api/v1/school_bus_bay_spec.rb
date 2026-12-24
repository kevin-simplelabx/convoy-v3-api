require "rails_helper"

# School Bus › Schools › a school › Bus Bay (C5): one School Bus Bay per school (name, Street View link, where to wait, up to
# 3 photos at 1200 px wide), saved on every change; Stops & Route Plans editing; Convoy Admin view only.
RSpec.describe "School Bus Bay" do
  let!(:company) { create(:company) }
  let!(:planner) { create(:user, company:, name: "Lim Planner", permissions: %w[plans]) }
  let!(:school) { within_tenant(company) { School.create!(name: "St. Stephen's School") } }
  let(:wide) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/bay-wide.jpg"), "image/jpeg") }

  def add_photo(file = wide)
    post api_v1_school_bus_bay_photos_path(school), params: { photo: file }
  end

  before { sign_in_as(planner) }

  it "answers Not set yet with the placeholder until something is saved" do
    get api_v1_school_bus_bay_path(school)
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to eq(school_id: school.id, name: nil, placeholder: "St. Stephen's School bus bay", street_view_url: nil, where_to_wait: nil,
                              photos: [], max_photos: 3, can_add_photo: true, set: false, updated_by: nil, updated_at: nil)
  end

  it "saves each change with who and when; the Street View link must be a web link" do
    put api_v1_school_bus_bay_path(school), params: { bus_bay: { name: " Main gate bus bay " } }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(name: "Main gate bus bay", set: true, updated_by: "Lim Planner", updated_at: be_present)

    put api_v1_school_bus_bay_path(school), params: { bus_bay: { where_to_wait: "Wait with your teacher.", street_view_url: "https://maps.app.goo.gl/x" } }, as: :json
    expect(json[:data]).to include(name: "Main gate bus bay", where_to_wait: "Wait with your teacher.", street_view_url: "https://maps.app.goo.gl/x")

    put api_v1_school_bus_bay_path(school), params: { bus_bay: { street_view_url: "javascript:alert(1)" } }, as: :json
    expect(response).to have_http_status(:unprocessable_content)

    put api_v1_school_bus_bay_path(school), params: { bus_bay: { name: "", street_view_url: "" } }, as: :json
    expect(json[:data]).to include(name: nil, street_view_url: nil)
    expect(within_tenant(company) { SchoolBusBay.count }).to eq(1)
  end

  it "takes up to 3 photos, shrunk to 1200 px wide, images only, and removes one" do
    AttachmentUploader.enable_processing = true
    add_photo
    expect(response).to have_http_status(:created), json.inspect
    photo = json[:data][:photos].sole
    expect(photo[:url]).to start_with("/api/v1/downloads/")
    expect(photo[:thumb_url]).to be_present
    stored = within_tenant(company) { Attachment.sole }
    expect(MiniMagick::Image.open(stored.file.path).dimensions).to eq([ 1200, 675 ])
    expect(json[:data]).to include(set: true, updated_by: "Lim Planner")

    add_photo(Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/bay-tall.jpg"), "image/jpeg"))
    tall = within_tenant(company) { Attachment.order(:id).last }
    expect(MiniMagick::Image.open(tall.file.path).dimensions).to eq([ 1200, 2134 ])

    add_photo
    expect(json[:data]).to include(can_add_photo: false)
    add_photo
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error][:message]).to eq("The bus bay already has 3 photos, the most allowed. Remove one first")

    delete api_v1_school_bus_bay_photo_path(school, stored.id)
    expect(response).to have_http_status(:ok)
    expect(json[:data][:photos].size).to eq(2)

    add_photo(Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/sample.pdf"), "application/pdf"))
    expect(response).to have_http_status(:unprocessable_content)
  ensure
    AttachmentUploader.enable_processing = false
  end

  it "needs Stops & Route Plans to change; others and Convoy Admin only read" do
    within_tenant(company) { SchoolBusBay.create!(school:, name: "Bay A") }
    [ create(:user, company:, permissions: %w[schools]), create(:user, :convoy_admin) ].each do |user|
      sign_in_as(user)
      patch api_v1_session_path, params: { company_id: company.id }, as: :json if user.convoy_admin?
      get api_v1_school_bus_bay_path(school)
      expect(json[:data][:name]).to eq("Bay A")
      put api_v1_school_bus_bay_path(school), params: { bus_bay: { name: "X" } }, as: :json
      expect(response).to have_http_status(:forbidden)
      add_photo
      expect(response).to have_http_status(:forbidden)
    end
  end

  it "gives the Convoy App's At school stop, falling back to the school name with no photos" do
    within_tenant(company) do
      expect(Schools::BusBay.app_card(school)).to eq(name: "St. Stephen's School bus bay", where_to_wait: nil, street_view_url: nil, photos: [])
      Schools::BusBay.new(school:, actor: planner).save(name: "Main gate", where_to_wait: "By the guard house")
      expect(Schools::BusBay.app_card(school.reload)).to include(name: "Main gate", where_to_wait: "By the guard house")
    end
  end
end
