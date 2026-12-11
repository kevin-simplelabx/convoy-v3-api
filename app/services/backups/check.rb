# Proves the newest backup restores (`bin/rails backups:check`, monthly by hand): downloads it, restores it into a
# scratch database <db>_restore_check, compares its tables with the live database, then drops the scratch database.
# Returns a summary; raises Backups::Error when there is no backup, the restore fails or tables are missing.
module Backups
  class Check < ApplicationService
    COUNTED = %w[users companies drivers vehicles trips].freeze

    def call
      raise Error, "No S3 in this environment" unless Backups.enabled?

      file = Backups.latest or raise Error, "No backup under s3://#{Backups.bucket}/#{DAILY}"
      conn = Backups.connection
      scratch = "#{conn[:database]}_restore_check"
      Tempfile.create([ "restore", ".dump" ], binmode: true) do |tmp|
        Backups.storage.get_object(Backups.bucket, file.key) { |chunk, _left, _total| tmp.write(chunk) }
        tmp.flush
        restore(conn, scratch, tmp.path)
        summary(conn, scratch, file)
      ensure
        Backups.run!(conn[:env], "dropdb", "--if-exists", *conn[:args], scratch)
      end
    end

    private

    def restore(conn, scratch, path)
      Backups.run!(conn[:env], "dropdb", "--if-exists", *conn[:args], scratch)
      Backups.run!(conn[:env], "createdb", *conn[:args], scratch)
      Backups.run!(conn[:env], "pg_restore", "--no-owner", "--no-privileges", "--exit-on-error", *conn[:args], "--dbname", scratch, path)
    end

    def summary(conn, scratch, file)
      tables = psql(conn, scratch, "SELECT tablename FROM pg_tables WHERE schemaname = 'public'").split("\n")
      missing = ActiveRecord::Base.connection.tables - tables
      raise Error, "#{file.key} restored without #{missing.join(', ')}" if missing.any?

      counts = COUNTED.index_with { psql(conn, scratch, "SELECT count(*) FROM #{it}").strip.to_i }
      { key: file.key, bytes: file.content_length, tables: tables.size, counts: }
    end

    def psql(conn, db, sql) = Backups.run!(conn[:env], "psql", *conn[:args], "--dbname", db, "--tuples-only", "--no-align", "--command", sql)
  end
end
