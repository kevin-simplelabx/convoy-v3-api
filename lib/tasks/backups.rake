namespace :backups do
  desc "Back up the database to S3 now (production; the nightly DatabaseBackupJob does the same)"
  task database: :environment do
    result = Backups::Database.call or abort "No S3 in this environment: nothing to back up to"
    puts "Backed up to s3://#{Backups.bucket}/#{result[:key]} (#{result[:bytes]} bytes)"
  end

  desc "Restore the newest backup into a scratch database, check it, then drop it (production, monthly)"
  task check: :environment do
    result = Backups::Check.call
    puts "#{result[:key]} (#{result[:bytes]} bytes) restores: #{result[:tables]} tables, " \
         "#{result[:counts].map { |t, n| "#{t}=#{n}" }.join(' ')}"
  rescue Backups::Error => e
    abort e.message
  end
end
