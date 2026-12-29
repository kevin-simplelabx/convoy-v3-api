# A trip's stop over every revision of its trip (V9-R2): what a rider's usual, a stop bell, a dry run's result and a copied
# stop point at; each revision has its own TripStop row for it (`trip_stops.line_id`). See TripRunLine.
# == Schema Information
#
# Table name: trip_stop_lines
# Database name: primary
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  company_id :bigint           not null
#  trip_id    :bigint           not null
#
# Indexes
#
#  index_trip_stop_lines_on_company_id  (company_id)
#  index_trip_stop_lines_on_trip_id     (trip_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_id => trips.id) ON DELETE => cascade
#
class TripStopLine < ApplicationRecord
  include TenantScoped
  include TripLine

  belongs_to :trip
  has_many :rows, class_name: "TripStop", foreign_key: :line_id, inverse_of: :line, dependent: nil
end
