# A shuttle timing over every revision of its trip (V9-R2). Everything outside the trip that points at a timing (runs,
# assignments, replacements, tracking links, notices, a rider's usual, alerts) keeps this id; each revision has its own
# TripRun row for it (`trip_runs.line_id`). The id is the id of the timing's first row. Gone with its last row.
# == Schema Information
#
# Table name: trip_run_lines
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
#  index_trip_run_lines_on_company_id  (company_id)
#  index_trip_run_lines_on_trip_id     (trip_id)
#
# Foreign Keys
#
#  fk_rails_...  (company_id => companies.id)
#  fk_rails_...  (trip_id => trips.id) ON DELETE => cascade
#
class TripRunLine < ApplicationRecord
  include TenantScoped
  include TripLine

  belongs_to :trip
  has_many :rows, class_name: "TripRun", foreign_key: :line_id, inverse_of: :line, dependent: nil
end
