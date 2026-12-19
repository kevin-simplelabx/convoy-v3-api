# V5-B3 (Q7, R2): who a notice goes to and how become two arrays. `audiences` (riders parents kids contact client school; which
# keys a notice may use depends on what it is for: Notices::Audiences) and `channels` (banner push sms) replace to_riders /
# to_parents / banner / push / sms (nothing is released yet). A School Bus notice to parents also reached the signed-in
# children, so it gets `kids` too. A push / SMS send row now says which audience it was for and whether
# the app sent it (else recorded only).
class NoticeAudiencesAndChannels < ActiveRecord::Migration[8.1]
  AUDIENCES = "ARRAY['riders', 'parents', 'kids', 'contact', 'client', 'school']::text[]".freeze
  CHANNELS = "ARRAY['banner', 'push', 'sms']::text[]".freeze

  def up
    add_column :notices, :audiences, :text, array: true, null: false, default: []
    add_column :notices, :channels, :text, array: true, null: false, default: []
    add_column :notice_deliveries, :audience, :string
    add_column :notice_deliveries, :delivered, :boolean, null: false, default: false

    # Small tables, no release yet: plain UPDATEs, then the old columns go.
    safety_assured do
      execute <<~SQL.squish
        UPDATE notices SET
          audiences = array_remove(ARRAY[CASE WHEN to_riders THEN 'riders' END, CASE WHEN to_parents THEN 'parents' END,
                                         CASE WHEN to_parents AND audience = 'school' THEN 'kids' END], NULL),
          channels = array_remove(ARRAY[CASE WHEN banner THEN 'banner' END, CASE WHEN push THEN 'push' END, CASE WHEN sms THEN 'sms' END], NULL)
      SQL
      execute <<~SQL.squish
        UPDATE notice_deliveries d SET audience = CASE WHEN n.to_riders THEN 'riders' ELSE 'parents' END
        FROM notices n WHERE n.id = d.notice_id
      SQL
      %i[to_riders to_parents banner push sms].each { remove_column :notices, it }
    end

    add_check_constraint :notices, "audiences <@ #{AUDIENCES}", name: "notices_audiences", validate: false
    add_check_constraint :notices, "cardinality(audiences) > 0", name: "notices_audiences_present", validate: false
    add_check_constraint :notices, "channels <@ #{CHANNELS}", name: "notices_channels", validate: false
    add_check_constraint :notices, "cardinality(channels) > 0", name: "notices_channels_present", validate: false
    add_check_constraint :notice_deliveries, "audience IS NULL OR audience = ANY (#{AUDIENCES})", name: "notice_deliveries_audience", validate: false
  end

  def down
    remove_check_constraint :notice_deliveries, name: "notice_deliveries_audience"
    %w[notices_audiences notices_audiences_present notices_channels notices_channels_present].each { remove_check_constraint :notices, name: it }
    add_column :notices, :to_riders, :boolean, null: false, default: true
    add_column :notices, :to_parents, :boolean, null: false, default: false
    add_column :notices, :banner, :boolean, null: false, default: true
    add_column :notices, :push, :boolean, null: false, default: false
    add_column :notices, :sms, :boolean, null: false, default: false
    safety_assured do
      execute <<~SQL.squish
        UPDATE notices SET to_riders = 'riders' = ANY (audiences), to_parents = 'parents' = ANY (audiences),
          banner = 'banner' = ANY (channels), push = 'push' = ANY (channels), sms = 'sms' = ANY (channels)
      SQL
    end
    remove_column :notice_deliveries, :delivered
    remove_column :notice_deliveries, :audience
    remove_column :notices, :channels
    remove_column :notices, :audiences
  end
end
