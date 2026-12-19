require "rails_helper"

# V5-G1: Convoy App splash taglines. The public list (active rows, bank order, no internal reference, cached + ETag), the
# seeded bank (183 rows, idempotent) and splash_audiences in the Convoy App session.
RSpec.describe "Convoy App splash taglines" do
  def line(code, audience, position, **attrs)
    AppTagline.create!({ code:, audience:, tagline: "Line #{code}", reference: "Some film", position: }.merge(attrs))
  end

  describe "GET /app/taglines" do
    before { Rails.cache.clear }

    it "lists the active rows in bank order without the reference, to anyone" do
      line("G01", "general", 2)
      line("K01", "kids", 1, min_age: 6, max_age: 10)
      line("P01", "parent", 3, active: false)
      line("G00", "general", 4, signature: true)

      get api_v1_app_taglines_path
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to eq([
        { code: "K01", audience: "kids", tagline: "Line K01", min_age: 6, max_age: 10, signature: false },
        { code: "G01", audience: "general", tagline: "Line G01", min_age: nil, max_age: nil, signature: false },
        { code: "G00", audience: "general", tagline: "Line G00", min_age: nil, max_age: nil, signature: true }
      ])
      expect(json[:meta]).to eq(count: 3)
      expect(response.body).not_to include("Some film")
    end

    it "answers 304 for the same ETag and serves the new list after a row is saved" do
      row = line("G01", "general", 1)
      get api_v1_app_taglines_path
      etag = response.headers["ETag"]
      expect(etag).to be_present

      get api_v1_app_taglines_path, headers: { "If-None-Match" => etag }
      expect(response).to have_http_status(:not_modified)

      row.update!(tagline: "Changed line")
      get api_v1_app_taglines_path, headers: { "If-None-Match" => etag }
      expect(response).to have_http_status(:ok)
      expect(json[:data].pluck(:tagline)).to eq([ "Changed line" ])
    end
  end

  describe "model" do
    it "keeps ages on kids lines only and in order" do
      expect(AppTagline.new(code: "G9", audience: "general", tagline: "x", position: 1, min_age: 6)).not_to be_valid
      expect(AppTagline.new(code: "K9", audience: "kids", tagline: "x", position: 1, min_age: 9, max_age: 6)).not_to be_valid
      expect(AppTagline.new(code: "X9", audience: "adult", tagline: "x", position: 1)).not_to be_valid
      expect(AppTagline.new(code: "K9", audience: "kids", tagline: "x" * 121, position: 1)).not_to be_valid
    end
  end

  describe "seed" do
    it "adds the 183 lines in bank order and leaves existing rows alone on a second run" do
      load Rails.root.join("db/seeds/99zf_app_taglines.rb")
      expect(AppTagline.count).to eq(183)
      expect(AppTagline.group(:audience).count).to eq("kids" => 59, "general" => 31, "parent" => 31, "school_staff" => 31, "corporate" => 31)
      expect(AppTagline.where(signature: true).pluck(:code)).to match_array(%w[K21 K52 G00 P00 S00 C00])
      expect(AppTagline.in_bank_order.first.code).to eq("K01")

      AppTagline.find_by!(code: "K01").update!(tagline: "Edited")
      load Rails.root.join("db/seeds/99zf_app_taglines.rb")
      expect(AppTagline.count).to eq(183)
      expect(AppTagline.find_by!(code: "K01").tagline).to eq("Edited")
    end
  end

  describe "splash_audiences" do
    let!(:rachel) { app_user(mobile: "9188 2045") }

    it "is general for a new account and parent once the Family has a child, in the session" do
      get api_v1_convoy_app_session_path, headers: app_as(rachel[1])
      expect(json[:data][:splash_audiences]).to eq([ "general" ])

      home = Household.create!(name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2", lat: 1.3236, lng: 103.93, created_by: rachel[0])
      home.members.create!(app_account: rachel[0], status: :active, admin: true, relationship: "Mother", invited_via: :creator, joined_at: 1.day.ago)
      get api_v1_convoy_app_session_path, headers: app_as(rachel[1])
      expect(json[:data][:splash_audiences]).to eq([ "general" ])

      home.dependants.create!(name: "Ethan Tan", birth_date: "2017-03-14", level: "P4", school_name: "St. Stephen's School")
      get api_v1_convoy_app_session_path, headers: app_as(rachel[1])
      expect(json[:data][:splash_audiences]).to eq([ "parent" ])
    end

    it "adds corporate for a company link, school_staff for a school link, and several at once" do
      employer = Struct.new(:company, :client)
      company = create(:company)
      plain = employer.new(company, instance_double(Client, id: 1, school: nil))
      school = employer.new(company, instance_double(Client, id: 2, school: instance_double(School)))
      allow(ConvoyApp::Shuttles).to receive(:employers).and_return([ plain ])
      expect(ConvoyApp::SplashAudiences.call(account: rachel[0])).to eq([ "corporate" ])

      allow(ConvoyApp::Shuttles).to receive(:employers).and_return([ school ])
      expect(ConvoyApp::SplashAudiences.call(account: rachel[0])).to eq([ "school_staff" ])

      allow(ConvoyApp::Shuttles).to receive(:employers).and_return([ plain, school ])
      expect(ConvoyApp::SplashAudiences.call(account: rachel[0])).to eq(%w[corporate school_staff])
    end
  end
end
