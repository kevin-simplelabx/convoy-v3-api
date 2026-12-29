# == Schema Information
#
# Table name: route_change_items
# Database name: primary
#
#  id              :bigint           not null, primary key
#  kind            :string           not null
#  params          :jsonb            not null
#  position        :integer          not null
#  company_id      :bigint           not null
#  route_change_id :bigint           not null
#
# Indexes
#
#  index_route_change_items_on_route_change_id_and_position  (route_change_id,position) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (route_change_id => route_changes.id) ON DELETE => cascade
#
# One line of a route change (RouteChanges::Diff): what kind and its data; the words are RouteChangeText's, in the reader's Time Format.
class RouteChangeItem < ApplicationRecord
  include TenantScoped

  belongs_to :route_change, inverse_of: :items

  validates :kind, inclusion: { in: RouteChangeText::KINDS }
end
