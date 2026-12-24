# Add or edit a driver's time off with its files in one step (the dialog's Save): new files are added, remove_file_ids
# go (from storage too). Refuses a file over 5 MB ("{name} is over 5 MB") or more than 5 files.
module DriverTimeOffs
  class Save < ApplicationService
    MAX_BYTES = 5.megabytes

    def initialize(time_off:, attributes:, user:, files: [], remove_file_ids: [])
      @time_off = time_off
      @attributes = attributes
      @user = user
      @files = Array(files).compact_blank
      @remove_ids = Array(remove_file_ids).compact_blank.map(&:to_i)
    end

    def call
      check_files!
      DriverTimeOff.transaction do
        @time_off.assign_attributes(@attributes)
        @time_off.created_by ||= @user
        @time_off.save!
        @time_off.files.where(id: @remove_ids).find_each(&:destroy!)
        @files.each { @time_off.files.create!(file: it, company_id: @time_off.company_id, uploaded_by: @user) }
      end
      @time_off.reload
    end

    private

    def check_files!
      big = @files.find { it.size > MAX_BYTES }
      raise Error.new("#{big.original_filename} is over 5 MB. Choose a smaller file", code: "file_too_big", field: :files) if big

      kept = @time_off.new_record? ? 0 : @time_off.files.where.not(id: @remove_ids).count
      return if kept + @files.size <= DriverTimeOff::MAX_FILES

      raise Error.new("A time off keeps up to #{DriverTimeOff::MAX_FILES} files. Remove one before adding another", code: "too_many_files", field: :files)
    end
  end
end
