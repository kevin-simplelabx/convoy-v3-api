# V8-R7 one-off: copies the files of the 13 old file tables into `attachments` (migration 20261224190100, or
# `bin/rails attachments:move` to rehearse on a copy of the production DB). It reads the old tables with SQL (their models
# are gone) and copies each stored file, with its thumb, from <old_model>/<mount>/<id>/ to attachment/file/<new id>/ on
# the same storage (disk, or S3 with copy_object). Safe to run twice: a row already copied (legacy_key) is left, and only
# its missing files are copied again. After the move, purge deletes the old folders (rake attachments:purge_legacy).
# Delete this class once production has moved and been purged (backlog).
#
#   Attachments::LegacyMove.call            # => { copied: n, skipped: n, missing_files: ["trip_stop_photo/photo/3/a.jpg", …] }
#   Attachments::LegacyMove.problems        # => [] when every old row has its attachment and its file at the new path
module Attachments
  class LegacyMove
    # table, the model it belonged to (the old store dir), the mount column, the owner (type + id column; data tables
    # own their file, so the owner is the row itself), the role, extra columns copied, and the company when the table
    # has no company_id.
    Source = Data.define(:table, :model, :mount, :owner_type, :owner_id, :role, :extra, :company_sql) do
      def initialize(table:, model:, mount:, owner_type:, owner_id: "id", role: "file", extra: {}, company_sql: "s.company_id") = super
      def key_sql = "'#{table}:' || s.id || ':#{mount}'"
    end

    SOURCES = [
      Source.new(table: "booking_attachments", model: "booking_attachment", mount: "file", owner_type: "Booking", owner_id: "booking_id",
                 extra: { "uploaded_by_id" => "uploaded_by_id", "uploaded_by_client_user_id" => "uploaded_by_client_user_id" }),
      Source.new(table: "trip_attachments", model: "trip_attachment", mount: "file", owner_type: "Trip", owner_id: "trip_id",
                 extra: { "uploaded_by_id" => "uploaded_by_id" }),
      Source.new(table: "driver_time_off_files", model: "driver_time_off_file", mount: "file", owner_type: "DriverTimeOff",
                 owner_id: "driver_time_off_id", extra: { "uploaded_by_id" => "uploaded_by_id" }),
      Source.new(table: "occurrence_time_change_files", model: "occurrence_time_change_file", mount: "file", owner_type: "OccurrenceTimeChange",
                 owner_id: "occurrence_time_change_id", extra: { "uploaded_by_id" => "uploaded_by_id" }),
      Source.new(table: "school_payout_files", model: "school_payout_file", mount: "file", owner_type: "SchoolPayoutAdjustment",
                 owner_id: "school_payout_adjustment_id", extra: { "name" => "name" },
                 company_sql: "(SELECT p.company_id FROM school_payout_adjustments a JOIN school_payouts p ON p.id = a.school_payout_id " \
                              "WHERE a.id = s.school_payout_adjustment_id)"),
      Source.new(table: "occurrence_report_photos", model: "occurrence_report_photo", mount: "image", owner_type: "OccurrenceDriverReport",
                 owner_id: "occurrence_driver_report_id", role: "photo", extra: { "caption" => "caption" }),
      Source.new(table: "school_bus_bay_photos", model: "school_bus_bay_photo", mount: "photo", owner_type: "SchoolBusBay",
                 owner_id: "school_bus_bay_id", role: "photo", extra: { "position" => "position" }),
      Source.new(table: "trip_stop_photos", model: "trip_stop_photo", mount: "photo", owner_type: "TripStop", owner_id: "trip_stop_id",
                 role: "photo", extra: { "position" => "position" }),
      Source.new(table: "trip_standby_photos", model: "trip_standby_photo", mount: "photo", owner_type: "TripStandby",
                 owner_id: "trip_standby_id", role: "photo", extra: { "position" => "position" }),
      Source.new(table: "vehicle_insurance_documents", model: "vehicle_insurance_document", mount: "file", owner_type: "VehicleInsuranceDocument"),
      Source.new(table: "vehicle_log_cards", model: "vehicle_log_card", mount: "file", owner_type: "VehicleLogCard",
                 extra: { "uploaded_by_id" => "uploaded_by_id" }),
      Source.new(table: "vehicle_handover_photos", model: "vehicle_handover_photo", mount: "photo", owner_type: "VehicleHandoverPhoto",
                 role: "photo", company_sql: "(SELECT h.company_id FROM vehicle_handovers h WHERE h.id = s.vehicle_handover_id)"),
      Source.new(table: "vehicle_handover_photos", model: "vehicle_handover_photo", mount: "marked_photo", owner_type: "VehicleHandoverPhoto",
                 role: "marked", company_sql: "(SELECT h.company_id FROM vehicle_handovers h WHERE h.id = s.vehicle_handover_id)"),
      Source.new(table: "dry_run_photos", model: "dry_run_photo", mount: "photo", owner_type: "DryRunPhoto", role: "photo")
    ].freeze

    def self.call(...) = new(...).call
    def self.problems(...) = new(...).problems
    def self.purge(confirm:, storage: Storage.new) = SOURCES.map { "#{it.model}/#{it.mount}/" }.uniq.to_h { [ it, storage.purge(it, confirm:) ] }

    def initialize(connection: ActiveRecord::Base.connection, storage: Storage.new)
      @db = connection
      @storage = storage
    end

    def call
      out = { copied: 0, skipped: 0, missing_files: [] }
      each_row do |source, row|
        id = row["attachment_id"] || insert(source, row)
        row["attachment_id"] ? out[:skipped] += 1 : out[:copied] += 1
        copy_files(source, row, id, out[:missing_files])
      end
      out
    end

    # Old rows with no attachment, or whose file was there before and is not at the new path.
    def problems
      list = []
      each_row do |source, row|
        next list << "#{source.table} #{row['id']} (#{source.mount}): not copied" unless row["attachment_id"]

        from, to = paths(source, row, row["attachment_id"])
        list << "#{source.table} #{row['id']} (#{source.mount}): file missing at #{to}" if !@storage.exists?(to) && @storage.exists?(from)
      end
      list
    end

    private

    def each_row
      SOURCES.each do |source|
        next unless @db.table_exists?(source.table) && @db.column_exists?(source.table, source.mount)

        @db.select_all(<<~SQL.squish).each { yield source, it }
          SELECT s.id, s.#{source.mount} AS file, a.id AS attachment_id
          FROM #{source.table} s LEFT JOIN attachments a ON a.legacy_key = #{source.key_sql}
          WHERE s.#{source.mount} IS NOT NULL ORDER BY s.id
        SQL
      end
    end

    def insert(source, row)
      columns = { "company_id" => source.company_sql, "attachable_type" => @db.quote(source.owner_type), "attachable_id" => "s.#{source.owner_id}",
                  "role" => @db.quote(source.role), "file" => "s.#{source.mount}", "legacy_key" => source.key_sql,
                  "created_at" => "s.created_at", "updated_at" => "s.updated_at" }.merge(source.extra.transform_values { "s.#{it}" })
      @db.select_value(<<~SQL.squish)
        INSERT INTO attachments (#{columns.keys.join(', ')})
        SELECT #{columns.values.join(', ')} FROM #{source.table} s WHERE s.id = #{Integer(row['id'])}
        ON CONFLICT (legacy_key) WHERE legacy_key IS NOT NULL DO UPDATE SET legacy_key = EXCLUDED.legacy_key
        RETURNING id
      SQL
    end

    # The file and its thumb (photos); a file missing at the old path is reported, never invented.
    def copy_files(source, row, id, missing)
      [ nil, "thumb" ].each do |version|
        from, to = paths(source, row, id, version)
        next if @storage.exists?(to)
        next @storage.copy(from, to) if @storage.exists?(from)

        missing << from if version.nil?
      end
    end

    def paths(source, row, id, version = nil)
      name = [ version, row["file"] ].compact.join("_")
      [ "#{source.model}/#{source.mount}/#{row['id']}/#{name}", "attachment/file/#{id}/#{name}" ]
    end

    # The CarrierWave store: S3 (fog, production) or the local root (storage/, tmp in test).
    class Storage
      def initialize(base = CarrierWave::Uploader::Base)
        @base = base
      end

      def exists?(path)
        if fog? then connection.head_object(@base.fog_directory, path) && true
        else File.exist?(local(path))
        end
      rescue Excon::Error::NotFound
        false
      end

      def copy(from, to)
        if fog?
          connection.copy_object(@base.fog_directory, from, @base.fog_directory, to, @base.fog_attributes.to_h)
        else
          FileUtils.mkdir_p(File.dirname(local(to)))
          FileUtils.cp(local(from), local(to))
        end
      end

      # The number of files under prefix; deletes them when confirm.
      def purge(prefix, confirm:)
        if fog?
          files = connection.directories.new(key: @base.fog_directory).files.all(prefix:).to_a
          files.each(&:destroy) if confirm
          files.size
        else
          dir = local(prefix)
          count = Dir.glob(File.join(dir, "**", "*")).count { File.file?(it) }
          FileUtils.rm_rf(dir) if confirm
          count
        end
      end

      private

      def fog? = @base.storage == CarrierWave::Storage::Fog
      def connection = @connection ||= Fog::Storage.new(@base.fog_credentials)
      def local(path) = File.join(@base.root.to_s, path)
    end
  end
end
