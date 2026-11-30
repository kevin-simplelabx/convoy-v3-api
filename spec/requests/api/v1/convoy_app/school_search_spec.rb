require "rails_helper"

# Convoy App › child form › School (C6 + C7): the school search over Convoy's school directory, and what saving a typed name
# does (listed school, a name Convoy matched, Not a School, or a new ask in Schools to Check).
RSpec.describe "Convoy App school search" do
  let!(:rachel) { app_user(mobile: "9188 2045") }
  let(:token) { rachel[1] }
  let(:child) { { name: "Ethan Tan", birth_date: "2016-03-14", level: "Primary 4" } }

  before do
    [ "Bedok Green Primary School", "Bedok South Primary School", "St. Stephen's School", "CHIJ St. Nicholas Girls' School",
      "Anglo-Chinese School (Junior)", "Admiralty Primary School", "Anchor Green Primary School", "Anderson Primary School",
      "Ang Mo Kio Primary School", "Ai Tong School" ].each { DirectorySchool.create!(name: it, source: "seed") }
    DirectorySchool.find_by!(name: "St. Stephen's School").update!(other_names: [ "SSS" ])
  end

  def search(q, token: self.token)
    get api_v1_convoy_app_schools_path, params: { q: }, headers: app_as(token)
    expect(response).to have_http_status(:ok), json.inspect
    json
  end

  def set_up(token: self.token)
    post api_v1_convoy_app_household_path, headers: app_as(token), as: :json,
                                           params: { household: { name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2" } }
  end

  def add_child(token: self.token, **over)
    post api_v1_convoy_app_household_dependants_path, params: { dependant: child.merge(over) }, headers: app_as(token), as: :json
    expect(response).to have_http_status(:created), json.inspect
    json[:data]
  end

  describe "GET /app/schools" do
    it "starts at 2 letters and matches every typed word at the start of a word" do
      expect(search("b")[:data]).to eq([])
      expect(json[:meta]).to eq(count: 0, typed: nil)
      expect(search("..")[:data]).to eq([]) # dots / apostrophes are not letters
      expect(search("b'")[:meta]).to eq(count: 0, typed: nil)

      expect(search("bedok gr")[:data].pluck(:name)).to eq([ "Bedok Green Primary School" ])
      expect(search("green")[:data].pluck(:name)).to eq([ "Anchor Green Primary School", "Bedok Green Primary School" ])
      expect(search("reen")[:data]).to eq([]) # not the start of a word
    end

    it "ignores dots and apostrophes, finds other names and words in brackets or after a hyphen" do
      expect(search("st stephens")[:data].pluck(:name)).to eq([ "St. Stephen's School" ])
      expect(search("ST. NICHOLAS GIRLS")[:data].pluck(:name)).to eq([ "CHIJ St. Nicholas Girls' School" ])
      expect(search("sss")[:data].pluck(:name)).to eq([ "St. Stephen's School" ])
      expect(search("chinese jun")[:data].pluck(:name)).to eq([ "Anglo-Chinese School (Junior)" ])
    end

    it "shows the first 6 by name with the total, and each school's levels" do
      company = create(:company)
      ActsAsTenant.with_tenant(company) do
        school = School.create!(name: "Admiralty Primary School")
        %w[P1 P2].each_with_index { |name, i| SchoolLevel.create!(school:, name:, position: i) }
      end

      data = search("school")[:data]
      expect(data.size).to eq(6)
      expect(json[:meta][:count]).to eq(10)
      expect(data.first).to include(name: "Admiralty Primary School", levels: %w[P1 P2])
      expect(data.second[:levels]).to eq(ConvoyApp::SchoolSearch::DEFAULT_LEVELS)
    end

    it "leaves out schools a Schools to Check decision took back, and lists new company schools" do
      ActsAsTenant.with_tenant(create(:company)) { School.create!(name: "Greenridge Primary School") }
      expect(search("greenridge")[:data].pluck(:name)).to eq([ "Greenridge Primary School" ])

      DirectorySchool.find_by!(name: "Greenridge Primary School").discard
      expect(search("greenridge")[:data]).to eq([])
    end

    it "says what saving the text as typed would do" do
      expect(search("st stephens school")[:meta][:typed]).to eq(name: "St. Stephen's School", listed: true, same_as: nil, note: nil)
      expect(search("greenridge  primary")[:meta][:typed]).to eq(name: "greenridge primary", listed: false, same_as: nil, note: SchoolCheck::NOT_LISTED_NOTE)

      sss = DirectorySchool.find_by!(name: "St. Stephen's School")
      SchoolCheck.create!(key: "st stephen bedok", name: "St Stephen Bedok", status: "same", directory_school: sss)
      expect(search("St Stephen Bedok")[:meta][:typed]).to eq(name: "St. Stephen's School", listed: false, same_as: { id: sss.id, name: "St. Stephen's School" },
                                                             note: "Convoy checked this name: it is St. Stephen's School. We will save it as that.")
    end

    it "needs an app token" do
      get api_v1_convoy_app_schools_path, params: { q: "bedok" }
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "saving a child's school" do
    before { set_up }

    it "sends a name that is not on the list to Schools to Check, once per child" do
      data = add_child(school_name: "Greenridge  Primary School")
      expect(data[:school]).to eq(id: nil, name: "Greenridge Primary School", listed: false)
      expect(data[:school_note]).to eq(SchoolCheck::NOT_LISTED_NOTE)

      check = SchoolCheck.sole
      expect(check).to have_attributes(key: "greenridge primary", name: "Greenridge Primary School", status: "to_check", asks_count: 1)
      expect(check.asks.sole).to have_attributes(name: "Greenridge Primary School", app_account_id: rachel[0].id, source: "Convoy app")

      patch api_v1_convoy_app_household_dependant_path(data[:id]), params: { dependant: { school_name: "Greenridge Primary School", level: "Primary 5" } },
                                                                   headers: app_as(token), as: :json
      expect(check.reload.asks_count).to eq(1)

      add_child(name: "Lucas Tan", school_name: "greenridge primary") # another spelling, same row
      expect(check.reload).to have_attributes(asks_count: 2, last_asked_at: be_present)
      expect(check.asks.pluck(:name)).to contain_exactly("Greenridge Primary School", "greenridge primary")
    end

    it "saves a typed listed name as that school and never sends it" do
      data = add_child(school_name: "st stephens")
      expect(data[:school]).to include(name: "St. Stephen's School", listed: true)
      expect(SchoolCheck.count).to eq(0)
    end

    it "saves a name Convoy matched as the listed school; a name marked Not a School stays as typed with no ask" do
      sss = DirectorySchool.find_by!(name: "St. Stephen's School")
      SchoolCheck.create!(key: "st stephen bedok", name: "St Stephen Bedok", status: "same", directory_school: sss)
      SchoolCheck.create!(key: "home", name: "Home school", status: "not_school")

      data = add_child(school_name: "St Stephen Bedok")
      expect(data[:school]).to eq(id: sss.id, name: "St. Stephen's School", listed: true)
      expect(data[:school_note]).to eq("Convoy checked this name: it is St. Stephen's School.")

      data = add_child(name: "Lucas Tan", school_name: "Home School")
      expect(data[:school]).to eq(id: nil, name: "Home School", listed: false)
      expect(SchoolCheckAsk.count).to eq(0)
    end

    it "keeps no empty Schools to Check row when the child form is refused" do
      post api_v1_convoy_app_household_dependants_path, params: { dependant: child.merge(school_name: "Greenridge", level: "") }, headers: app_as(token), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(SchoolCheck.count).to eq(0)
    end
  end
end
