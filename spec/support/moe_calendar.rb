# The built-in MOE School Calendar (V8-C4) is platform data every company reads, like the regions: made once from its
# seed outside any transaction; a spec that changes its days rolls back with its example.
RSpec.configure do |config|
  config.before(:suite) { Calendar.sync_moe! }
end
