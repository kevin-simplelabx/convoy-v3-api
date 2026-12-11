# Database backups in the production S3 bucket (the CarrierWave bucket, prefix backups/). Only where the credentials have
# s3 (production): staging and development have no backups. Keys hold the time, so the newest sorts last.
#   backups/daily/<db>-YYYY-MM-DD-HHMM.dump     every night (Backups::Database), deleted after 35 days (bucket lifecycle)
#   backups/monthly/<db>-YYYY-MM-DD-HHMM.dump   the 1st of the month, deleted after 400 days
# Restore guide: .notes/deploy.md § Backups.
module Backups
  Error = Class.new(StandardError)
  DAILY = "backups/daily/".freeze
  MONTHLY = "backups/monthly/".freeze

  module_function

  def enabled? = Rails.application.credentials.s3.present?
  def bucket = Rails.application.credentials.s3.fetch(:bucket)

  # Specs set a mocked connection.
  def storage = @storage ||= Fog::Storage.new(CarrierWave::Uploader::Base.fog_credentials)

  def storage=(connection)
    @storage = connection
  end

  # Uploads the file (multipart past 50 MB, encrypted at rest) and checks the stored size.
  def upload(key, path)
    File.open(path, "rb") do |f|
      storage.directories.new(key: bucket).files.create(key:, body: f, encryption: "AES256", multipart_chunk_size: 50.megabytes)
    end
    stored = storage.head_object(bucket, key).headers["Content-Length"].to_i
    raise Error, "#{key} is #{stored} bytes in S3, expected #{File.size(path)}" unless stored == File.size(path)
  end

  def copy(from, to) = storage.copy_object(bucket, from, bucket, to, "x-amz-server-side-encryption" => "AES256")

  # The newest backup under the prefix (a Fog file: key, content_length, body), or nil.
  def latest(prefix = DAILY) = storage.directories.get(bucket, prefix:)&.files&.max_by(&:key)

  # libpq arguments and password of the primary database, for pg_dump / pg_restore / psql.
  def connection
    db = ActiveRecord::Base.connection_db_config.configuration_hash
    args = { "--host" => db[:host], "--port" => db[:port]&.to_s, "--username" => db[:username] }.compact.flat_map { |k, v| [ k, v ] }
    { args:, env: { "PGPASSWORD" => db[:password].to_s }, database: db.fetch(:database) }
  end

  # Runs a PostgreSQL client command; raises Backups::Error with its message when it fails.
  def run!(env, *cmd)
    out, err, status = Open3.capture3(env, *cmd)
    raise Error, "#{cmd.first} failed: #{err.strip.truncate(500)}" unless status.success?

    out
  end
end
