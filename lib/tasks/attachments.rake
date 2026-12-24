namespace :attachments do
  desc "V8-R7 one-off: copy the old file tables into attachments without dropping them (rehearsal on a copy of the production DB)"
  task move: :environment do
    r = Attachments::LegacyMove.call
    puts "#{r[:copied]} copied, #{r[:skipped]} already there, #{r[:missing_files].size} files missing at the old path"
    r[:missing_files].each { puts "  missing: #{it}" }
    problems = Attachments::LegacyMove.problems
    puts problems.any? ? "Problems:\n#{problems.join("\n")}" : "Check: every old row has its attachment and its file"
  end

  desc "Every attachment's file (and a photo's thumb) is on the storage"
  task verify: :environment do
    storage = Attachments::LegacyMove::Storage.new
    all = ActsAsTenant.without_tenant { Attachment.find_each.to_a }
    missing = all.reject { storage.exists?(File.join(it.file.store_dir, it[:file])) }
    puts "#{all.size} attachments, #{missing.size} without their file"
    missing.each { puts "  #{it.attachable_type} #{it.attachable_id} #{it.role}: #{it.file.path}" }
    abort if missing.any?
  end

  desc "V8-R7 one-off, after the move migration: delete the old files (old store folders). Lists them; CONFIRM=1 deletes"
  task purge_legacy: :environment do
    abort "The old tables are still there: run the move migration first" if ActiveRecord::Base.connection.table_exists?(:trip_stop_photos)

    r = Attachments::LegacyMove.purge(confirm: ENV["CONFIRM"] == "1")
    r.each { |prefix, count| puts "#{prefix}: #{count} files#{' deleted' if ENV['CONFIRM'] == '1'}" }
    puts "Nothing deleted. Run again with CONFIRM=1 to delete them" unless ENV["CONFIRM"] == "1"
  end
end
