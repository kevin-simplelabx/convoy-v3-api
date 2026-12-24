require "rails_helper"
require "fog/aws"

# V8-R7 one-off: the old file tables are gone from the schema, so the examples make two of them again (inside the
# example's transaction): one file-only table (trip_stop_photos) and one table that keeps its data (vehicle log cards).
RSpec.describe Attachments::LegacyMove, :tenant do
  let(:db) { ActiveRecord::Base.connection }
  let(:company) { ActsAsTenant.current_tenant }
  let(:trip) { create(:trip) }
  let(:stop) { trip.stops.first }
  let(:card) { VehicleLogCard.new(vehicle: create(:vehicle), file: Rack::Test::UploadedFile.new(file_fixture("sample.pdf"), "application/pdf")).tap(&:save!) }
  let(:storage) { described_class::Storage.new }

  before do
    db.create_table(:trip_stop_photos) do |t|
      t.bigint :company_id, null: false
      t.bigint :trip_stop_id, null: false
      t.string :photo, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    db.add_column :vehicle_log_cards, :file, :string
    db.add_column :attachments, :legacy_key, :string
    db.add_index :attachments, :legacy_key, unique: true, where: "legacy_key IS NOT NULL"
  end

  def old_row(table, values)
    db.select_value("INSERT INTO #{table} (#{values.keys.join(', ')}) VALUES (#{values.values.map { db.quote(it) }.join(', ')}) RETURNING id")
  end

  def put(path, body = "bytes")
    if storage.send(:fog?) then Fog::Storage.new(CarrierWave::Uploader::Base.fog_credentials).put_object("convoy-test", path, body)
    else FileUtils.mkdir_p(File.dirname(storage.send(:local, path))) && File.binwrite(storage.send(:local, path), body)
    end
  end

  def setup_rows
    described_class.purge(confirm: true) # leftovers of earlier runs in the test storage
    now = Time.current
    photo_id = old_row(:trip_stop_photos, company_id: company.id, trip_stop_id: stop.id, photo: "gate.jpg", position: 2, created_at: now, updated_at: now)
    put("trip_stop_photo/photo/#{photo_id}/gate.jpg", "photo")
    put("trip_stop_photo/photo/#{photo_id}/thumb_gate.jpg", "thumb")
    card.file_attachment.destroy!
    db.execute("UPDATE vehicle_log_cards SET file = 'card.pdf' WHERE id = #{card.id}")
    put("vehicle_log_card/file/#{card.id}/card.pdf", "card")
    lost_id = old_row(:trip_stop_photos, company_id: company.id, trip_stop_id: stop.id, photo: "lost.jpg", created_at: now, updated_at: now)
    [ photo_id, lost_id ]
  end

  shared_examples "the move" do
    it "copies rows and files (with the thumb), reports a lost file, and is safe to run twice" do
      photo_id, lost_id = setup_rows

      result = described_class.call
      expect(result).to include(copied: 3, skipped: 0, missing_files: [ "trip_stop_photo/photo/#{lost_id}/lost.jpg" ])

      photo = stop.photos.find_by!(file: "gate.jpg")
      expect(photo).to have_attributes(role: "photo", position: 2, company_id: company.id)
      expect(storage.exists?("attachment/file/#{photo.id}/gate.jpg")).to be(true)
      expect(storage.exists?("attachment/file/#{photo.id}/thumb_gate.jpg")).to be(true)
      expect(card.reload.file_attachment).to have_attributes(role: "file", file_identifier: "card.pdf")
      expect(storage.exists?("attachment/file/#{card.file_attachment.id}/card.pdf")).to be(true)
      expect(described_class.problems).to be_empty

      expect(described_class.call).to include(copied: 0, skipped: 3)
      expect(Attachment.count).to eq(3)

      expect(described_class.purge(confirm: false)).to include("trip_stop_photo/photo/" => 2, "vehicle_log_card/file/" => 1)
      described_class.purge(confirm: true)
      expect(storage.exists?("trip_stop_photo/photo/#{photo_id}/gate.jpg")).to be(false)
      expect(storage.exists?("attachment/file/#{photo.id}/gate.jpg")).to be(true)
    end
  end

  context "on disk" do
    it_behaves_like "the move"
  end

  context "in S3" do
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

    it_behaves_like "the move"
  end
end
