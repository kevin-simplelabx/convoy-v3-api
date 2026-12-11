require "rails_helper"
require "fog/aws"

RSpec.describe Backups::Database do
  let(:storage) { Fog::Storage.new(provider: "AWS", aws_access_key_id: "id", aws_secret_access_key: "secret", region: "ap-southeast-1") }
  let(:keys) { storage.directories.get("convoy-test").files.map(&:key).sort }
  let(:db) { ActiveRecord::Base.connection_db_config.database }

  before do
    Fog.mock!
    storage.directories.create(key: "convoy-test")
    Backups.storage = storage
    allow(Rails.application.credentials).to receive(:s3).and_return({ bucket: "convoy-test", region: "ap-southeast-1" })
  end

  after do
    Backups.storage = nil
    Fog::Mock.reset
    Fog.unmock!
  end

  def pg_dump_writes(content, ok: true)
    allow(Open3).to receive(:capture3) do |_env, *cmd|
      File.write(cmd[cmd.index("--file") + 1], content)
      [ "", ok ? "" : "pg_dump: error: server version mismatch", instance_double(Process::Status, success?: ok) ]
    end
  end

  it "dumps the primary database to backups/daily/ with the time in the key" do
    pg_dump_writes("PGDMP sample")

    result = described_class.call(now: Time.zone.local(2026, 12, 11, 4, 15))

    expect(result).to eq(key: "backups/daily/#{db}-2026-12-11-0415.dump", bytes: 12)
    expect(keys).to eq([ result[:key] ])
    expect(storage.get_object("convoy-test", result[:key]).body).to eq("PGDMP sample")
    expect(Open3).to have_received(:capture3).with(hash_including("PGPASSWORD"), "pg_dump", "--format=custom", "--no-owner",
                                                   "--no-privileges", any_args, db)
  end

  it "also keeps a monthly copy on the 1st" do
    pg_dump_writes("PGDMP sample")

    described_class.call(now: Time.zone.local(2027, 1, 1, 4, 15))

    expect(keys).to eq([ "backups/daily/#{db}-2027-01-01-0415.dump", "backups/monthly/#{db}-2027-01-01-0415.dump" ])
  end

  it "fails loudly and uploads nothing when pg_dump fails" do
    pg_dump_writes("", ok: false)

    expect { described_class.call }.to raise_error(Backups::Error, /pg_dump failed: .*version mismatch/)
    expect(keys).to be_empty
  end

  it "does nothing without S3 (staging, development)" do
    allow(Rails.application.credentials).to receive(:s3).and_return(nil)
    allow(Open3).to receive(:capture3)

    expect(described_class.call).to be_nil
    expect(Open3).not_to have_received(:capture3)
  end
end
