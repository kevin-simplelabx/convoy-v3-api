# Nightly backup (DatabaseBackupJob): pg_dump --format=custom of the primary database to backups/daily/, and on the 1st of
# the month a copy in backups/monthly/. Not the Solid Queue / Solid Cache databases (nothing to keep). Does nothing
# without S3 (staging, development). Raises Backups::Error when pg_dump or the upload fails, so the job shows as failed.
module Backups
  class Database < ApplicationService
    def initialize(now: Time.current)
      @now = now
    end

    # { key:, bytes: } or nil (no S3).
    def call
      return unless Backups.enabled?

      conn = Backups.connection
      key = "#{DAILY}#{conn[:database]}-#{@now.strftime('%Y-%m-%d-%H%M')}.dump"
      Tempfile.create([ "backup", ".dump" ]) do |tmp|
        Backups.run!(conn[:env], "pg_dump", "--format=custom", "--no-owner", "--no-privileges", *conn[:args], "--file", tmp.path, conn[:database])
        Backups.upload(key, tmp.path)
        Backups.copy(key, key.sub(DAILY, MONTHLY)) if @now.day == 1
        Rails.logger.info("[backup] #{key} #{File.size(tmp.path)} bytes")
        { key:, bytes: File.size(tmp.path) }
      end
    end
  end
end
