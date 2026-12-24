require "rails_helper"

# V8-D1 Bus Attendants + Managed Bus Attendants: details, unique mobile, usual points, files, NRIC switch (Q14).
RSpec.describe "Bus attendants" do
  let(:company) { create(:company) }
  let(:admin) { create(:user, :admin, company:) }
  let(:pdf) { fixture_file_upload("sample.pdf", "application/pdf") }
  let(:png) { fixture_file_upload("photo.png", "image/png") }

  before { travel_to Time.zone.local(2026, 12, 26, 9, 0) }

  def save(id: nil, **attrs)
    body = { attendant: { name: "Siti Aminah", phone: "9111 2233" }.merge(attrs) }
    id ? patch(api_v1_attendant_path(id), params: body, as: :json) : post(api_v1_attendants_path, params: body, as: :json)
  end

  def attendant(**attrs) = ActsAsTenant.with_tenant(company) { Attendant.create!({ name: "Mdm Rosnah", phone: "+6591112233" }.merge(attrs)) }

  def nric_on! = company.update!(attendant_nric_files_enabled: true)
  def tenant(&) = ActsAsTenant.with_tenant(company, &)

  context "as a user who changes the fleet" do
    before { sign_in_as(admin) }

    it "saves an own attendant with usual points, licence date and one note or split notes" do
      save(email: "Siti@Mail.com ", licence_valid_until: "2027-01-20",
           usual_pickup_attributes: { name: "Blk 139 Tampines St 11", address: "139 Tampines St 11", lat: 1.3456, lng: 103.9456,
                                      place: { name: "Blk 139", lat: 1.3455, lng: 103.9455, address: "139 Tampines St 11" },
                                      street_view_url: "none", notes_split: false, note: "Wait at the void deck" },
           usual_dropoff_attributes: { name: "Tampines MRT", lat: 1.3540, lng: 103.9450, notes_split: true, note: "Gate B", attendant_note: "Walk to exit B" })
      expect(response).to have_http_status(:created), json.inspect
      data = json[:data]
      expect(data).to include(kind: "own", email: "siti@mail.com", phone: "+65 9111 2233", licence_valid_until: "2027-01-20",
                              licence_status: "ending", licence_days_left: 25, employer: nil, files: { nric: 0, licence: 0, other: 0 },
                              nric_files_enabled: false, can_open_nric: false)
      expect(data[:usual_pickup]).to include(role: "pickup", note: "Wait at the void deck", attendant_note: "Wait at the void deck", notes_split: false,
                                             street_view_url: "none", place: { name: "Blk 139", lat: 1.3455, lng: 103.9455, address: "139 Tampines St 11" })
      expect(data[:usual_dropoff]).to include(note: "Gate B", attendant_note: "Walk to exit B", notes_split: true)

      save(id: data[:id], usual_dropoff_attributes: { _destroy: true }, licence_valid_until: "2026-12-01")
      expect(json[:data]).to include(usual_dropoff: nil, licence_status: "expired")
      expect(tenant { Attendant.find(data[:id]).usual_point(:dropoff).name }).to eq("Blk 139 Tampines St 11")
    end

    it "needs the name, mobile and, for a managed one, who they work for" do
      save(name: "", phone: "")
      expect(json).to have_error_field("name", code: "required", message: "Enter the name of the bus attendant")
      expect(json).to have_error_field("phone", code: "required")

      save(kind: "managed", name: "Mdm Lim")
      expect(json).to have_error_field("employer_name", code: "required", message: "Pick who Mdm Lim works for, or type the name")

      external = tenant { Operator.create!(kind: "external", name: "One-off Bus") }
      save(kind: "managed", name: "Mdm Lim", employer_operator_id: external.id)
      expect(json).to have_error_field("employer_operator_id", code: "invalid")

      save(kind: "managed", name: "Mdm Lim", employer_name: "Kind Hearts Agency", employer_phone: "6222 3344", email: "bad")
      expect(json).to have_error_field("email", message: "Check the email bad")
      save(kind: "managed", name: "Mdm Lim", employer_name: "Kind Hearts Agency", employer_phone: "6222 3344")
      expect(json[:data]).to include(kind: "managed", employer: { operator_id: nil, name: "Kind Hearts Agency", phone: "+65 6222 3344" })

      get api_v1_attendants_path, params: { kind: "managed" }
      expect(json[:data].pluck(:name)).to eq([ "Mdm Lim" ])
      get api_v1_attendants_path, params: { kind: "own" }
      expect(json[:data]).to eq([])
    end

    it "refuses a mobile another kept attendant has, by digits, and names that record" do
      attendant(kind: "managed", employer_name: "Agency")
      save(phone: "+65 9111-2233")
      expect(json).to have_error_field("phone", code: "attendant_mobile_taken",
                                                message: "+65 9111 2233 is already the number of Mdm Rosnah in Managed Bus Attendants. Use that record, or check the number")

      ActsAsTenant.with_tenant(company) { Attendant.kept.first.discard! }
      save(phone: "91112233")
      expect(response).to have_http_status(:created)
    end

    it "adds licence and other files (PDF or photo, with limits) and links them" do
      a = attendant
      post files_api_v1_attendant_path(a), params: { kind: "licence", file: pdf }
      expect(response).to have_http_status(:created), json.inspect
      post files_api_v1_attendant_path(a), params: { kind: "licence", file: png }
      post files_api_v1_attendant_path(a), params: { kind: "licence", file: pdf }
      expect(response).to have_http_status(:unprocessable_content)
      expect(json.dig(:error, :message)).to eq("Up to 2 files for the licence. Remove one first")

      post files_api_v1_attendant_path(a), params: { kind: "other", file: fixture_file_upload("route.csv", "text/csv") }
      expect(response).to have_http_status(:unprocessable_content)
      post files_api_v1_attendant_path(a), params: { kind: "passport", file: pdf }
      expect(json).to have_error_field("kind")

      get api_v1_attendant_path(a)
      expect(json.dig(:data, :files)).to eq(nric: 0, licence: 2, other: 0)
      licence = json.dig(:data, :documents, :licence)
      expect(licence.first).to include(name: "sample.pdf", content_type: "application/pdf", url: a_string_starting_with("/api/v1/downloads/"))
      expect(json.dig(:data, :documents, :nric)).to be_nil

      post file_link_api_v1_attendant_path(a, file_id: licence.first[:id])
      expect(json[:data][:expires_at]).to eq(1.hour.from_now.as_json)
      delete file_api_v1_attendant_path(a, file_id: licence.first[:id])
      expect(json.dig(:data, :files, :licence)).to eq(1)
    end

    it "keeps NRIC files behind the company switch: refused when off, 5-minute links logged when on, hidden when off again" do
      a = attendant
      post files_api_v1_attendant_path(a), params: { kind: "nric", file: png }
      expect(response).to have_http_status(:forbidden)
      expect(json.dig(:error, :code)).to eq("nric_files_off")

      nric_on!
      post files_api_v1_attendant_path(a), params: { kind: "nric", file: png }
      expect(response).to have_http_status(:created)
      file = json.dig(:data, :documents, :nric, 0)
      expect(file).not_to have_key(:url)
      expect(json[:data]).to include(nric_files_enabled: true, can_open_nric: true)
      stored = tenant { Attachment.find(file[:id]) }
      expect(stored).to have_attributes(sensitive: true, role: "nric")
      expect(stored.file.thumb).to be_blank # kept as sent: no second copy of an NRIC

      post file_link_api_v1_attendant_path(a, file_id: file[:id])
      link = json.dig(:data, :url)
      expect(json.dig(:data, :expires_at)).to eq(5.minutes.from_now.as_json)
      get link
      expect(response).to have_http_status(:ok)
      expect(tenant { FileAccessLog.where(attachment_id: file[:id]).order(:id).pluck(:event, :user_id) }).to eq([ [ "link", admin.id ], [ "open", admin.id ] ])

      travel 6.minutes
      get link
      expect(response).to have_http_status(:not_found)
      travel_back
      travel_to Time.zone.local(2026, 12, 26, 9, 0)

      post file_link_api_v1_attendant_path(a, file_id: file[:id])
      link = json.dig(:data, :url)
      company.update!(attendant_nric_files_enabled: false)
      get link
      expect(response).to have_http_status(:not_found)
      get api_v1_attendant_path(a)
      expect(json[:data]).to include(files: { nric: 1, licence: 0, other: 0 }, can_open_nric: false)
      expect(json.dig(:data, :documents, :nric)).to be_nil
      post file_link_api_v1_attendant_path(a, file_id: file[:id])
      expect(response).to have_http_status(:forbidden)
      delete file_api_v1_attendant_path(a, file_id: file[:id])
      expect(response).to have_http_status(:forbidden)
    end

    it "purges the files and usual points when the attendant is deleted, and keeps the access log" do
      nric_on!
      a = attendant
      post files_api_v1_attendant_path(a), params: { kind: "nric", file: pdf }
      nric = tenant { Attachment.find(json.dig(:data, :documents, :nric, 0, :id)) }
      path = nric.file.path
      post file_link_api_v1_attendant_path(a, file_id: nric.id)
      save(id: a.id, name: "Mdm Rosnah", usual_pickup_attributes: { name: "Blk 610 Hougang" })

      delete api_v1_attendant_path(a)
      expect(response).to have_http_status(:no_content)
      tenant do
        expect(Attachment.where(attachable: a)).to be_empty
        expect(AttendantPlace.where(attendant_id: a.id)).to be_empty
        expect(FileAccessLog.find_by(event: "link")).to have_attributes(attachment_id: nil, user_id: admin.id)
        expect(Attendant.find(a.id)).to have_attributes(name: "Mdm Rosnah", phone: "+6591112233")
      end
      expect(File.exist?(path)).to be(false)
    end
  end

  it "lets other users read but not change attendants or open NRIC files" do
    nric_on!
    a = attendant
    nric = tenant { a.nric_files.create!(file: pdf) }
    sign_in_as(create(:user, company:, permissions: %w[dash]))
    get api_v1_attendants_path
    expect(json[:data].first).to include(name: "Mdm Rosnah", files: { nric: 1, licence: 0, other: 0 })
    get api_v1_attendant_path(a)
    expect(json[:data]).to include(can_open_nric: false)
    expect(json.dig(:data, :documents, :nric)).to be_nil
    post file_link_api_v1_attendant_path(a, file_id: nric.id)
    expect(response).to have_http_status(:forbidden)
    save(id: a.id, name: "X")
    expect(response).to have_http_status(:forbidden)
  end

  it "lets Convoy Admin turn the switch on per company (audited), never open NRIC files" do
    a = attendant
    sign_in_as(create(:user, :convoy_admin))
    patch api_v1_company_path(company), params: { company: { attendant_nric_files_enabled: true } }, as: :json
    expect(response).to have_http_status(:ok), json.inspect
    expect(json.dig(:data, :attendant_nric_files_enabled)).to be(true)
    expect(Flipper.enabled?(:attendant_nric_files, company)).to be(true)
    expect(Flipper.enabled?(:attendant_nric_files, create(:company))).to be(false)
    expect(company.audits.last.audited_changes).to eq("attendant_nric_files_enabled" => [ false, true ])

    patch api_v1_session_path, params: { company_id: company.id }, as: :json
    nric = tenant { a.nric_files.create!(file: pdf) }
    get api_v1_attendant_path(a)
    expect(json[:data]).to include(nric_files_enabled: true, can_open_nric: false)
    post file_link_api_v1_attendant_path(a, file_id: nric.id)
    expect(response).to have_http_status(:forbidden)
  end
end
