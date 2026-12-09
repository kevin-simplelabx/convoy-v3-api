# The bell's Trips section (V3 G3): when the user last opened the bell, per user (events after it are unseen).
class AddTripsSeenAtToUserNotificationPreferences < ActiveRecord::Migration[8.1]
  def change
    add_column :user_notification_preferences, :trips_seen_at, :datetime
  end
end
