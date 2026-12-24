require "rails_helper"

# Convoy Admin › Schools to Check (C7): school names parents typed that are not on Convoy's list, grouped by tidied name,
# and the decisions (Added as New School, Same as a Listed School, Not a School).
RSpec.describe "Schools to Check" do
  let!(:admin) { create(:user, :convoy_admin, name: "Convoy Admin") }
  let!(:sss) { DirectorySchool.create!(name: "St. Stephen's School", source: "seed") }
  let!(:bedok) { DirectorySchool.create!(name: "Bedok Green Primary School", source: "seed") }
  let(:home) { Household.create!(name: "Tan Family", postal: "460412", block: "412", street: "Bedok North Ave 2") }

  # A parent adds a child with this school typed (the Convoy App path).
  def typed(name, child: "Child #{SecureRandom.hex(3)}", account: nil)
    ConvoyApp::Households::SaveDependant.call(household: home, account:, params: { name: child, birth_date: "2017-01-01", level: "P2", school_name: name })
  end

  def decide(check, **attrs)
    patch api_v1_school_check_path(check), params: { school_check: attrs }, as: :json
  end

  before { sign_in_as(admin) }

  it "is only for Convoy Admin" do
    sign_in_as(create(:user, :owner))
    get api_v1_school_checks_path
    expect(response).to have_http_status(:forbidden)
    patch api_v1_school_check_path(0), params: { school_check: { status: "added" } }, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it "groups spellings into one row with every ask, most parents first, and counts the tabs" do
    rachel = app_user(mobile: "9188 2045")[0]
    travel_to(3.days.ago) { typed("Greenridge Primary School", account: rachel) }
    typed("greenridge primary")
    typed("Greenridge Primary")
    typed("St Stephen Bedok")

    sign_in_as(admin) # app_user signed in on the Convoy App
    get api_v1_school_checks_path
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data].pluck(:name)).to eq([ "Greenridge Primary", "St Stephen Bedok" ])
    row = json[:data].first
    expect(row).to include(key: "greenridge primary", status: "to_check", status_label: "To Check", asks_count: 3, note: nil, updated_by: nil,
                           looks_like: { id: bedok.id, name: "Bedok Green Primary School" }) # HTML near: "greenridge" starts with "green"
    expect(row[:also_typed_as]).to contain_exactly("Greenridge Primary School", "greenridge primary")
    expect(row[:asks].pluck(:by)).to eq([ "A parent", "A parent", "Rachel Tan" ])
    expect(json[:data].second[:looks_like]).to eq(id: sss.id, name: "St. Stephen's School")
    expect(json[:meta]).to include(tab: "to_check", counts: { to_check: 2, done: 0 })

    get api_v1_school_checks_path, params: { tab: "done" }
    expect(json[:data]).to eq([])
  end

  it "Added as New School: the name joins the directory (everyone finds it) and its children are on it" do
    child = typed("Greenridge Primary")
    check = SchoolCheck.sole

    decide(check, status: "added", note: "MOE school opening 2027")
    expect(response).to have_http_status(:ok), json.inspect
    expect(json[:data]).to include(status: "added", note: "MOE school opening 2027", updated_by: "Convoy Admin")
    row = DirectorySchool.find_by!(name_key: "greenridge primary")
    expect(row).to have_attributes(name: "Greenridge Primary", source: "school_check", created_by: admin)
    expect(child.reload).to have_attributes(directory_school_id: row.id, school_note: nil)
    expect(ConvoyApp::SchoolSearch.new("greenridge").call[:rows].pluck(:name)).to eq([ "Greenridge Primary" ])

    get api_v1_school_checks_path, params: { tab: "done" }
    expect(json[:data].sole[:listed_school]).to eq(id: row.id, name: "Greenridge Primary", listed: true)
    expect(json[:meta][:counts]).to eq(to_check: 0, done: 1)

    decide(check, status: "to_check") # taken back: out of the search from then on
    expect(row.reload).to be_discarded
    expect(ConvoyApp::SchoolSearch.new("greenridge").call[:rows]).to eq([])
    decide(check, status: "added")
    expect(row.reload).to be_kept
  end

  it "Same as a Listed School: children who carry the name move to that school at once" do
    first = typed("St Stephen Bedok")
    second = typed("st. stephen bedok")
    check = SchoolCheck.sole

    decide(check, status: "same")
    expect(response).to have_http_status(:unprocessable_content)
    expect(json[:error][:message]).to eq("Choose the school in the MOE list that this one is (not itself)")

    decide(check, status: "same", directory_school_id: sss.id)
    expect(json[:data]).to include(status: "same", status_label: "Same as a Listed School", listed_school: { id: sss.id, name: "St. Stephen's School", listed: true })
    [ first, second ].each do |dep|
      expect(dep.reload).to have_attributes(directory_school_id: sss.id, school_name: "St. Stephen's School",
                                            school_note: "Convoy checked this name: it is St. Stephen's School.")
    end
    expect(first.audits.last.audited_changes).to include("school_name" => [ "St Stephen Bedok", "St. Stephen's School" ])

    decide(check, status: "same", directory_school_id: bedok.id) # a later change applies from then on
    expect(first.reload.school_name).to eq("Bedok Green Primary School")
  end

  it "Not a School: status only, the name stays with the child; a note can be saved alone" do
    child = typed("Home school")
    check = SchoolCheck.sole

    decide(check, status: "not_school")
    expect(json[:data]).to include(status: "not_school", status_label: "Not a School", listed_school: nil)
    expect(child.reload).to have_attributes(school_name: "Home school", directory_school_id: nil)

    decide(check, note: "Parent teaches at home")
    expect(json[:data]).to include(status: "not_school", note: "Parent teaches at home")

    decide(check, status: "maybe")
    expect(json[:error][:message]).to eq("Choose a decision for this school")
  end

  it "closes a waiting name when a transport company adds that school in Convoy OS" do
    child = typed("Greenridge Primary")
    ActsAsTenant.with_tenant(create(:company)) { School.create!(name: "Greenridge Primary School") }

    expect(SchoolCheck.sole).to have_attributes(status: "added", note: "Already on the school list")
    expect(child.reload).to have_attributes(school_name: "Greenridge Primary School", directory_school_id: be_present)
  end

  it "lists the directory for the Listed School picker" do
    get api_v1_directory_schools_path, params: { q: "st steph" }
    expect(json[:data]).to eq([ { id: sss.id, name: "St. Stephen's School", other_names: [], source: "seed" } ])
    get api_v1_directory_schools_path
    expect(json[:meta][:count]).to eq(2)
  end
end
