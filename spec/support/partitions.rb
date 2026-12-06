# Monthly partitions made inside an example roll back with its transaction, so every Sync would make them again (DDL on each
# example). Make the months the specs use once, outside any transaction; they stay in the test database. Kept to the months
# the suite writes (Oct 2025 to Jun 2027 on 06/12/2026): a query with no date filter plans every partition, so more cost time.
RSpec.configure do |config|
  config.before(:suite) { Occurrences::Partitions.ensure!(Date.new(2025, 10, 1), Date.new(2027, 6, 1)) }
end
