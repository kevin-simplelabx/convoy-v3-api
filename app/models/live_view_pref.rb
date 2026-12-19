# == Schema Information
#
# Table name: live_view_prefs
# Database name: primary
#
#  id           :bigint           not null, primary key
#  view_ids     :bigint           default([]), not null, is an Array
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  company_id   :bigint           not null
#  last_view_id :bigint
#  user_id      :bigint           not null
#
# Indexes
#
#  index_live_view_prefs_on_company_id              (company_id)
#  index_live_view_prefs_on_last_view_id            (last_view_id)
#  index_live_view_prefs_on_user_id_and_company_id  (user_id,company_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (last_view_id => live_views.id) ON DELETE => nullify
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
# One user's Live Ops tabs (V5-D1): the order they dragged the tabs into and the tab open last. Ids of views the user can no
# longer see are dropped on read; views not in the list go last.
class LiveViewPref < ApplicationRecord
  include TenantScoped

  MAX_VIEWS = 200

  belongs_to :user
  belongs_to :last_view, class_name: "LiveView", optional: true

  normalizes :view_ids, with: ->(v) { Array(v).compact_blank.map(&:to_i).uniq.first(MAX_VIEWS) }
end
