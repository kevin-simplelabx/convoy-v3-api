# Sample data, idempotent: every file in db/seeds runs in name order and can be re-run safely.
#   bin/rails db:seed            all
#   SEED=10_fleet bin/rails db:seed   one file
# A production host (not staging, StagingOnlyEnv.production_host?) loads only the platform reference data: the sample
# companies, users and trips (public passwords in CLAUDE.md) never reach it. Its first Convoy Admin comes from
# `bin/rails users:create_convoy_admin`.
reference = %w[00_0_regions 00_1_moe_calendar 01_vehicle_types 02_seed_helpers 03_message_terms 04_banks 04a_directory_schools 05_ura_subzones 99zf_app_taglines]
files = Dir[Rails.root.join("db/seeds/*.rb")].sort
files = files.select { |f| File.basename(f, ".rb") == ENV["SEED"] } if ENV["SEED"].present?
files = files.select { |f| reference.include?(File.basename(f, ".rb")) } if StagingOnlyEnv.production_host?

# Sample bell / inbox lines are not pushed to the phones signed in on staging.
Push.pausing do
  files.each do |file|
    puts "Seeding #{File.basename(file)}"
    load file
  end
end
