require "rails_helper"

# Convoy Admin > App Releases (CRUD, Convoy Admin only) and the public "What's new" read of the Driver app / Convoy App.
RSpec.describe "App Releases" do
  let(:admin) { create(:user, :convoy_admin, name: "Convoy Admin") }
  let(:items) do
    [ { icon: "volume_up", title_en: "Sounds", line_en: "A sound for each step", title_zh_hans: "提示音", line_zh_hans: "每一步都有提示音", title_zh_hant: "提示音", line_zh_hant: "每一步都有提示音" },
      { icon: "help", title_en: "Help Centre", line_en: "Pictures of the real screens" } ]
  end

  def release_body(version, status: "live", **extra)
    { app_release: { app: "driver", version:, build: 2, release_date: "2026-12-07", status:, items: }.merge(extra) }
  end

  describe "Convoy Admin" do
    before { sign_in_as(admin) }

    it "adds, lists newest version first, edits and deletes a release" do
      post api_v1_app_releases_path, params: release_body("1.0.9"), as: :json
      expect(response).to have_http_status(:created), json.inspect
      expect(json[:data]).to include(version: "1.0.9", status: "live", live: true, created_by: "Convoy Admin", highlights_count: 2,
                                     summary: "Sounds | Help Centre", languages_label: "English only in places")
      expect(json[:data][:items].pluck(:position)).to eq([ 1, 2 ])
      post api_v1_app_releases_path, params: release_body("1.0.10", status: "draft"), as: :json
      post api_v1_app_releases_path, params: release_body("1.0.2"), as: :json
      id = AppRelease.find_by!(version: "1.0.9").id

      get api_v1_app_releases_path(app: "driver")
      expect(json[:data].pluck(:version)).to eq(%w[1.0.10 1.0.9 1.0.2])
      expect(json[:meta]).to include(count: 3, in_app_now: { version: "1.0.9", release_date: "2026-12-07" }, max_items: 5)
      expect(json[:meta][:icons]).to include(volume_up: "Sound")

      items[1].merge!(title_zh_hans: "说明", line_zh_hans: "图片", title_zh_hant: "說明", line_zh_hant: "圖片")
      patch api_v1_app_release_path(id), params: release_body("1.0.9", app: "consumer", items: items.reverse), as: :json
      expect(json[:data]).to include(app: "driver", languages_label: "English, 简体, 繁體", updated_by: "Convoy Admin")
      expect(json[:data][:items].pluck(:title_en)).to eq([ "Help Centre", "Sounds" ])

      delete api_v1_app_release_path(id)
      expect(response).to have_http_status(:no_content)
      expect(AppReleaseItem.where(app_release_id: id)).to be_empty
    end

    it "checks the version, the highlights and the icon" do
      post api_v1_app_releases_path, params: release_body("1.0"), as: :json
      expect(json.dig(:error, :details, :version)).to eq([ "1.0 is not a version. Enter three numbers like 1.0.2" ])
      post api_v1_app_releases_path, params: release_body("1.0.1"), as: :json
      post api_v1_app_releases_path, params: release_body("1.0.1"), as: :json
      expect(json.dig(:error, :details, :version)).to eq([ "Version 1.0.1 is already released for this app. Enter a higher version, or edit that release" ])
      post api_v1_app_releases_path, params: release_body("1.0.3", items: []), as: :json
      expect(json.dig(:error, :message)).to eq("Add at least one highlight")
      post api_v1_app_releases_path, params: release_body("1.0.3", items: Array.new(6) { items.first }), as: :json
      expect(json.dig(:error, :message)).to eq("A release has up to 5 highlights")
      post api_v1_app_releases_path, params: release_body("1.0.3", items: [ items.first.merge(icon: "rocket") ]), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      post api_v1_app_releases_path, params: release_body("1.0.3", items: [ items.first.merge(title_en: " ") ]), as: :json
      expect(json.dig(:error, :message)).to include("Add an English title")
      expect(AppRelease.where(version: "1.0.3")).to be_empty
      # the same version may exist in the other app
      post api_v1_app_releases_path, params: release_body("1.0.1", app: "consumer"), as: :json
      expect(response).to have_http_status(:created)
    end

    it "does not touch the saved release when an update is refused" do
      post api_v1_app_releases_path, params: release_body("1.0.1"), as: :json
      id = json.dig(:data, :id)
      patch api_v1_app_release_path(id), params: release_body("1.0.1", items: [ items.first.merge(icon: "rocket") ]), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(AppRelease.find(id).items.pluck(:icon)).to eq(%w[volume_up help])
    end
  end

  it "is for Convoy Admin only" do
    owner = create(:user, :owner, company: create(:company))
    sign_in_as(owner)
    get api_v1_app_releases_path
    expect(response).to have_http_status(:forbidden)
    post api_v1_app_releases_path, params: release_body("1.0.1"), as: :json
    expect(response).to have_http_status(:forbidden)
  end

  describe "public read" do
    before do
      sign_in = admin
      { "1.0.0" => "live", "1.0.9" => "live", "1.0.10" => "live", "1.1.0" => "draft" }.each do |v, status|
        AppReleases::Save.call(release: AppRelease.new, attributes: { app: "driver", version: v, release_date: "2026-12-07", status: }, items:, user: sign_in)
      end
      AppReleases::Save.call(release: AppRelease.new, attributes: { app: "consumer", version: "2.0.0", release_date: "2026-12-07", status: "live" }, items:, user: sign_in)
    end

    it "lists live releases up to the installed version, compared as numbers, without signing in" do
      get api_v1_app_store_releases_path(app: "driver", up_to: "1.0.10")
      expect(response).to have_http_status(:ok)
      expect(json[:data].pluck(:version)).to eq(%w[1.0.10 1.0.9 1.0.0])
      expect(json[:meta]).to include(app: "driver", up_to: "1.0.10", lang: "en", count: 3)
      get api_v1_app_store_releases_path(app: "driver", up_to: "1.0.9")
      expect(json[:data].pluck(:version)).to eq(%w[1.0.9 1.0.0])
      get api_v1_app_store_releases_path(app: "driver")
      expect(json[:data].pluck(:version)).to eq(%w[1.0.10 1.0.9 1.0.0])
      get api_v1_app_store_releases_path(app: "consumer")
      expect(json[:data].pluck(:version)).to eq([ "2.0.0" ])
    end

    it "answers in the language asked and falls back to English" do
      get api_v1_app_store_releases_path(app: "driver", up_to: "1.0.0", lang: "zh-Hans")
      expect(json[:data].first[:items]).to eq([ { icon: "volume_up", title: "提示音", line: "每一步都有提示音" },
                                                { icon: "help", title: "Help Centre", line: "Pictures of the real screens" } ])
      get api_v1_app_store_releases_path(app: "driver", up_to: "1.0.0", lang: "fr")
      expect(json[:meta][:lang]).to eq("en")
      expect(json[:data].first[:items].first).to eq({ icon: "volume_up", title: "Sounds", line: "A sound for each step" })
      expect(json[:data].first).to include(version: "1.0.0", build: nil, release_date: "2026-12-07")
    end

    it "refuses an unknown app or a version that is not three numbers" do
      get api_v1_app_store_releases_path(app: "web")
      expect(response).to have_http_status(:not_found)
      get api_v1_app_store_releases_path(app: "driver", up_to: "1.0")
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "is cached and refreshed when a release is saved" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      get api_v1_app_store_releases_path(app: "driver")
      expect(json[:meta][:count]).to eq(3)
      AppRelease.find_by!(app: "driver", version: "1.1.0").update!(status: "live")
      get api_v1_app_store_releases_path(app: "driver")
      expect(json[:data].pluck(:version)).to eq(%w[1.1.0 1.0.10 1.0.9 1.0.0])
      AppRelease.find_by!(app: "driver", version: "1.1.0").destroy!
      get api_v1_app_store_releases_path(app: "driver")
      expect(json[:meta][:count]).to eq(3)
      # a highlight edited in place also refreshes it
      AppRelease.find_by!(app: "driver", version: "1.0.0").items.first.update!(title_en: "Changed")
      get api_v1_app_store_releases_path(app: "driver", up_to: "1.0.0")
      expect(json[:data].first[:items].first[:title]).to eq("Changed")
    end
  end
end
