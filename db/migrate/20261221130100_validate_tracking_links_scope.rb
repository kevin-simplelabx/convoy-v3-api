# Validates the CHECK added by AddSeriesToTrackingLinks.
class ValidateTrackingLinksScope < ActiveRecord::Migration[8.1]
  def change
    validate_check_constraint :tracking_links, name: "tracking_links_scope_check"
  end
end
