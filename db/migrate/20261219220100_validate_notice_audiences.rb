# Validates the CHECKs added by NoticeAudiencesAndChannels and indexes `audiences` (the Convoy App writer and the Portal pick
# notices by audience).
class ValidateNoticeAudiences < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    validate_check_constraint :notices, name: "notices_audiences"
    validate_check_constraint :notices, name: "notices_audiences_present"
    validate_check_constraint :notices, name: "notices_channels"
    validate_check_constraint :notices, name: "notices_channels_present"
    validate_check_constraint :notice_deliveries, name: "notice_deliveries_audience"
    add_index :notices, :audiences, using: :gin, algorithm: :concurrently
  end
end
