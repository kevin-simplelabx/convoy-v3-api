# The five regions are reference data (companies and driver accounts point to them). Made once outside any transaction, like the
# partitions; a spec that switches a region rolls back with its example.
RSpec.configure do |config|
  config.before(:suite) { Country.sync_presets! }
end
