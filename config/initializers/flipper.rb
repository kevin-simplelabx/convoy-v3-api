# Flipper (approved 2026-12-26): per-company feature switches. The actor is a Company (flipper_id "Company;<id>").
# Production / development keep them in flipper_features / flipper_gates; tests use the memory adapter, reset before
# every example (spec/support/flipper.rb). Switches are read and written through Company (FeatureSwitches).
require "flipper/adapters/active_record"

Flipper.configure do |config|
  config.adapter { Rails.env.test? ? Flipper::Adapters::Memory.new : Flipper::Adapters::ActiveRecord.new }
end
