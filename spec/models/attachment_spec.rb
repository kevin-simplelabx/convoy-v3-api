require "rails_helper"

# V8-R7: one table for the files of a record (HasAttachments), with the rules of the owner's declaration.
RSpec.describe Attachment, :tenant do
  let(:pdf) { Rack::Test::UploadedFile.new(file_fixture("sample.pdf"), "application/pdf") }
  let(:png) { Rack::Test::UploadedFile.new(file_fixture("photo.png"), "image/png") }
  let(:trip) { create(:trip) }

  it "takes the file given before the owner and role (built through the association) and keeps its details" do
    attachment = trip.attachments.create!(file: pdf)

    expect(attachment).to have_attributes(role: "file", attachable: trip, company_id: trip.company_id, name: "sample.pdf",
                                          content_type: "application/pdf", byte_size: file_fixture("sample.pdf").size, position: 0)
    expect(attachment.file.path).to end_with("attachment/file/#{attachment.id}/sample.pdf")
  end

  it "follows the owner's profile: a stop photo is an image with a thumb, a PDF is refused" do
    stop = trip.stops.first
    photo = stop.photos.create!(photo: png)

    expect(photo.file.versions[:thumb].path).to end_with("attachment/file/#{photo.id}/thumb_photo.png")
    expect(stop.photos.new(file: pdf)).not_to be_valid
  end

  it "stops at the owner's limit with its message" do
    Trip::MAX_ATTACHMENTS.times { trip.attachments.create!(file: pdf) }

    extra = trip.attachments.new(file: pdf)
    expect(extra).not_to be_valid
    expect(extra.errors[:base]).to eq([ "A trip takes up to 10 files. Remove one, then add this file" ])
  end

  describe "has_attachment (one file read like a mounted uploader)" do
    let(:card) { VehicleLogCard.create!(vehicle: create(:vehicle), file: pdf) }

    it "keeps the file as an attachment, links through it, replaces it in place and goes with the record" do
      attachment = card.file_attachment
      expect(card.file).to be_a(AttachmentUploader).and be_present
      expect(attachment).to have_attributes(role: "file", attachable: card)
      expect(Download.verifier.verified(Download.token_for(card, :file), purpose: Download::PURPOSE)["gid"]).to eq(attachment.to_global_id.to_s)

      card.update!(file: png)
      expect(card.reload.file_attachment).to have_attributes(id: attachment.id, name: "photo.png")

      expect { card.destroy! }.to change(described_class, :count).by(-1)
    end

    it "needs the file" do
      expect(VehicleLogCard.new(vehicle: create(:vehicle))).not_to be_valid
    end
  end
end
